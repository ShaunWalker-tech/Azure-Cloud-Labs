# Azure Cloud Labs

Hands-on Azure labs I completed while building my cloud engineering skills. Every lab folder contains a full write-up, screenshots from my own deployment, and honest notes about what went right and what I'd fix.

## Labs

| # | Lab | What I built | Key skills |
|---|-----|--------------|-----------|
| 01 | [Static website on Blob Storage](./lab01-static-website) | A public website hosted with no server | Resource groups, storage accounts, static hosting, PaaS / serverless |
| 02 | [Secure 2-tier web application](./lab02-secure-2tier-app) | A public web tier and a private database tier on one VNet | Virtual networks, subnetting, NSGs, jump-host SSH access |
| 03 | [Modernizing to PaaS and securing secrets](./lab03-paas-keyvault) | Replaced a VM database with Azure SQL, secured its password with Key Vault and Managed Identity | Azure SQL Database, Key Vault, RBAC, Managed Identity, observability |
| 04 | [Infrastructure as Code with Terraform](./lab04-terraform-iac) | A resource group, VNet, subnet, and NSG deployed, changed, and destroyed entirely from code | Terraform, IaC, state management, init / plan / apply / destroy |
| 05 | [Governance and security hardening](./lab05-governance-security) | A Reader-only test user, a VM size policy, and a $50 budget with alerts on one resource group | RBAC, Entra ID, Azure Policy, Cost Management, NIST CSF |
| 06 | [AWS to Azure migration with Azure Migrate](./lab06-aws-to-azure-migrate) | A Windows Server moved from AWS EC2 to an Azure VM: discovered, assessed, replicated, tested, and cut over | Azure Migrate, multi-cloud Terraform, replication, test migration, cutover, quota and pre-flight planning |
| 07 | [Azure cost visibility dashboard](./lab07-cost-visibility-dashboard) | A $200 budget with alerts at $50 / $100 / $200, emailed through an action group and a Logic App, plus spend broken out by service and resource group | Cost Management, budgets, action groups, Logic Apps, Log Analytics, Workbooks, Terraform |
| 08 | [Azure uptime monitor](./lab08-uptime-monitor) | A Python function that checks a site every 5 minutes and sends an email and text when it goes down, tested with a simulated outage | Azure Functions, Application Insights, KQL alerts, action groups, Terraform, drift |

More labs will be added as I complete them.

## How each lab is organized

```
labNN-topic/
â”œâ”€â”€ README.md          Write-up: objective, architecture, steps, screenshots, lessons
â”œâ”€â”€ terraform/         Terraform config, for IaC labs (state files are git-ignored)
â””â”€â”€ docs/
    â””â”€â”€ screenshots/   Numbered screenshots from my own deployment
```

## About

**Shaun Walker** | [GitHub](https://github.com/ShaunWalker-tech) | [LinkedIn](https://www.linkedin.com/in/shaun-walker-667855349)
