# Azure Office Domain

This project automates the deployment of a secure Azure environment for a small office, including:

- Virtual network and subnets, with a network security group on the server subnet
- Site-to-site VPN gateway
- Windows Server VM on `Standard_B2als_v2` (promote it to a domain controller after apply)
- Optional second domain controller VM
- Azure Files Premium storage, with AD DS integration done after promotion
- Key Vault for the VM administrator password, VPN pre-shared key, and storage account key
- Recovery Services vault backups for the domain controller VMs and the file share
- Log Analytics workspace and diagnostic settings
- Example scripts for domain promotion and Azure Files AD join

## Prerequisites

- [Terraform](https://www.terraform.io/downloads.html) 1.5 or newer
- [Azure CLI](https://docs.microsoft.com/en-us/cli/azure/install-azure-cli)
- Azure subscription permission to create resources and role assignments (`Owner`, or `Contributor` plus `User Access Administrator`)

Register these resource providers once per subscription if they are not already registered:

```sh
az provider register --namespace Microsoft.KeyVault
az provider register --namespace Microsoft.RecoveryServices
az provider register --namespace Microsoft.OperationalInsights
```

## Remote state

Terraform state for this stack contains passwords and storage keys. Keep it in Azure Storage, not on a laptop and not in git.

The AzureRM backend locks the state blob with a lease while `plan` or `apply` is running, so a second operation waits instead of writing the blob at the same time. You do not create a separate lock resource.

1. Create a storage account used only for state. Pick a globally unique account name.

   ```sh
   az group create --name rg-tfstate --location westeurope

   az storage account create \
     --name sttfstateexample \
     --resource-group rg-tfstate \
     --location westeurope \
     --sku Standard_LRS \
     --kind StorageV2 \
     --min-tls-version TLS1_2 \
     --allow-blob-public-access false \
     --https-only true

   az storage account blob-service-properties update \
     --account-name sttfstateexample \
     --resource-group rg-tfstate \
     --enable-versioning true \
     --enable-delete-retention true \
     --delete-retention-days 30

   az storage container create \
     --name tfstate \
     --account-name sttfstateexample \
     --auth-mode login
   ```

2. Give the identity that runs Terraform `Storage Blob Data Contributor` on that storage account. `use_azuread_auth` uses this role to read, write, and lease the state blob. No storage account key goes in the backend file.

3. From `terraform/`, copy the example and replace the four placeholders:

   ```sh
   cp backend.tf.example backend.tf
   ```

   `backend.tf` is gitignored. A backend block cannot use variables, so the names are literals in that file.

4. Initialize and, if you already have local state, move it:

   ```sh
   terraform init -migrate-state
   ```

## Configure variables

```sh
cd terraform
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars`. Replace the subscription ID, office public IP, office CIDR, storage account name, and Key Vault name. `203.0.113.10` is a documentation address.

`key_vault_allowed_ips` must include the public IP of the machine running Terraform, as a `/32`, because the vault firewall denies everyone else. Azure platform services are still allowed.

Leave `vm_admin_password` and `vpn_shared_key` unset. Terraform generates them with `random_password` and stores them in Key Vault. Set either variable only when you already have a value to use. Both variables are `sensitive`.

`enable_secondary_dc` defaults to `false`. Set it to `true` to deploy `dc02` in the same subnet, with the same NSG and the same backup policy. Promoting `dc02` and configuring replication is a follow-up step; this does not modify an existing `dc01` beyond the shared configuration.

## Deploy

```sh
az login
terraform init
terraform plan
terraform apply
```

The identity running apply needs permission to create role assignments. Terraform grants that identity `Key Vault Secrets Officer` so it can write secrets. The first apply waits 60 seconds after the role assignment because Azure RBAC is eventually consistent.

Read the generated values from Key Vault, not from a tfvars file:

```sh
az keyvault secret show --vault-name kv-acct-office01 --name vm-admin-password --query value -o tsv
az keyvault secret show --vault-name kv-acct-office01 --name vpn-shared-key --query value -o tsv
az keyvault secret show --vault-name kv-acct-office01 --name files-storage-key --query value -o tsv
```

Put the VPN pre-shared key on the office firewall. The state file also contains these values, which is why state stays in the locked storage account.

After apply, promote the domain controller with `terraform/scripts/ad_config.ps1` and join Azure Files to AD DS with `terraform/scripts/enable_files_ad.ps1`.

## What the configuration restricts

- The server subnet and the domain controller NICs use `nsg-dc`. RDP is allowed only from the virtual network and `office_address_space`. RDP, SSH, and WinRM from the Internet are denied, and every other inbound flow is denied. There is no `0.0.0.0/0` RDP rule.
- The file share firewall denies public access except `office_public_ip`. The server subnet reaches the share through a `Microsoft.Storage` service endpoint. Azure Backup is allowed as a trusted Azure service.
- Key Vault uses RBAC, 90-day soft delete, and purge protection. Purge protection cannot be turned off, and a deleted vault name cannot be reused until the retention period ends.
- The domain controller VMs and the Azure Files share are enrolled in a Recovery Services vault with a daily backup policy. Vault soft delete is always on in this provider version. Immutability is `Unlocked` so a lab can still be removed; set it to `Locked` when the backup data must be immutable.
- Diagnostic logs for the vault, Key Vault, NSG, VPN gateway, virtual network, and file share go to a Log Analytics workspace. Workspace local authentication is disabled.

## Continuous integration

`.github/workflows/terraform-ci.yml` runs on pushes and pull requests, with `contents: read`:

- `terraform fmt -check -recursive`
- `terraform init -backend=false` and `terraform validate`
- `tflint`
- Trivy configuration scan of `terraform/` (HIGH and CRITICAL fail the job)

The `plan` job runs only when the repository variable `AZURE_OIDC_ENABLED` is `true`. It logs in with `azure/login` OIDC (`id-token: write` on that job only). Create a federated credential for this repository, then set:

- Variable `AZURE_OIDC_ENABLED` = `true`
- Secrets `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `OFFICE_PUBLIC_IP`, `OFFICE_ADDRESS_SPACE`

Dependabot updates the Terraform providers and the GitHub Actions used by that workflow.

## Security warning

Do not use the documentation IPs, subscription ID, or example names in production. Replace them before deploying. Do not commit `terraform.tfvars`, `backend.tf`, state, or plan output.

## Cleanup

```sh
terraform destroy
```

Key Vault purge protection keeps a deleted vault for 90 days. Backup recovery points are retained when a protected VM is destroyed. Empty the vault in the portal before the resource group can be deleted if destroy stops on those resources.
