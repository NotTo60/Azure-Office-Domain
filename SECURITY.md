# Security Policy

## Reporting a vulnerability

Report security issues privately through GitHub Security Advisories:

[https://github.com/NotTo60/Azure-Office-Domain/security/advisories/new](https://github.com/NotTo60/Azure-Office-Domain/security/advisories/new)

Include what is affected, the potential impact, and steps to reproduce if you have them. Do not include VPN pre-shared keys, VM passwords, storage keys, Terraform state, or other live credentials.

Please allow time to investigate before any public disclosure. A public GitHub issue is not a safe place for an undisclosed vulnerability.

## Secrets

Do not commit Terraform variable files, `backend.tf`, state, or plan output. Those files are gitignored. Supply the subscription ID and office network values at apply time. Leave the VM administrator password and VPN pre-shared key unset so Terraform generates them and stores them in Key Vault. State still contains those values, so keep state in the locked Azure Storage backend.
