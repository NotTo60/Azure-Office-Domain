# Security Policy

## Reporting a vulnerability

Report security issues privately through GitHub Security Advisories:

[https://github.com/NotTo60/Azure-Office-Domain/security/advisories/new](https://github.com/NotTo60/Azure-Office-Domain/security/advisories/new)

Include what is affected, the potential impact, and steps to reproduce if you have them. Do not include VPN pre-shared keys, VM passwords, storage keys, Terraform state, or other live credentials.

Please allow time to investigate before any public disclosure. A public GitHub issue is not a safe place for an undisclosed vulnerability.

## Secrets

Do not commit Terraform variable files, state, or plan output. Those files are gitignored. Supply subscription IDs, VPN pre-shared keys, and VM administrator passwords at apply time.
