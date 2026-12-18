config {
  call_module_type = "local"
  force            = false
}

plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

# State lives in an Azure Storage backend copied from backend.tf.example.
# That file is not part of the module, so there is no backend block to lint.
rule "terraform_workspace_remote" {
  enabled = false
}

plugin "azurerm" {
  enabled = true
  version = "0.33.0"
  source  = "github.com/terraform-linters/tflint-ruleset-azurerm"
}

# The bundled size list is not a complete catalog of current VM sizes.
rule "azurerm_windows_virtual_machine_invalid_size" {
  enabled = false
}

# Purge protection and backup retain-on-destroy already keep secrets and
# recovery points. prevent_destroy on the file share would block terraform destroy.
rule "azurerm_resources_missing_prevent_destroy" {
  enabled = false
}
