# Lab 08: Azure Uptime Monitor

I built a serverless monitor that checks a website **every 5 minutes**, saves every result, and sends an **email and a text** when the site goes down. The Azure resources are built with **Terraform**, and the check itself is a **Python** Azure Function.

The goal is a business outcome, not a list of services: **the owner hears about an outage from the monitor, not from a customer.** I proved it by breaking the target on purpose. The alert fired about 10 minutes later, Terraform found and corrected the change, and the alert resolved on its own.

> This is a hands-on lab in my own Azure subscription, not a production system. Everything was torn down at the end.

| | |
|---|---|
| **Difficulty** | Beginner to intermediate |
| **Time** | About 5.5 hours over three evenings (Dec 21, 23 and 28, 2026) |
| **Regions** | East US, with the Function App and its plan in West US 2 (see [Problem 1](#problems-i-hit-and-how-i-fixed-them)) |
| **Concepts** | Azure Functions, timer triggers, Table Storage, Application Insights, KQL log alerts, action groups, Terraform drift |

---

## Results at a glance

| Test | Result |
|---|---|
| Healthy site | Checks logged `PASS` every 5 minutes, with response times of 34 to 45 ms |
| Simulated outage | `FAIL` recorded as `Connection refused - server unreachable` |
| Alert | Sev 1 alert **fired at 8:09 PM**, about 10 minutes after I broke the target |
| Notifications | `Fired` and `Resolved` texts arrived; the `Resolved` email also arrived once I had fixed an unverified email receiver |
| Recovery | Terraform changed 1 resource back; the alert **resolved at 8:40 PM** |
| Teardown | Resource group deleted; `az group exists` returned `false` |

## Architecture

```mermaid
flowchart LR
    Timer["Timer trigger<br/>every 5 minutes"] --> Func["func-uptime-shaunw1<br/>check_website (Python 3.11)"]
    Func -->|HTTP GET| Site["Target website<br/>(TARGET_URL)"]
    Func -->|"PASS / SLOW / FAIL row"| Table["stuptimeshaunw1<br/>uptimechecks table"]
    Func -->|"logs, incl. SITE DOWN"| AI["appi-uptime-shaunw1<br/>(Application Insights)"]
    AI --> LAW["log-uptime-shaunw1<br/>(Log Analytics)"]
    Rule["alert-uptime-shaunw1-site-down<br/>KQL query every 5 min, Sev 1"] -->|queries| AI
    Rule -->|fires / resolves| AG["ag-uptime-shaunw1<br/>(action group)"]
    AG --> Email["Email"]
    AG --> SMS["SMS"]
```

There are **two separate deployments**. Terraform builds the infrastructure, then the Python code is uploaded as a zip package. Infrastructure changes are rare and riskier; code changes are frequent, so they are kept apart.

**How each check is classified** ([`check_website.py`](./function_app/check_website/check_website.py)):

| Status | When |
|---|---|
| `PASS` | HTTP 200 in 5 seconds or less, with no error text on the page |
| `SLOW` | HTTP 200, but slower than 5 seconds |
| `FAIL` | Any other status code, connection error, 10-second timeout, or a page containing both "error" and "404" |

Anything other than `PASS` logs a `SITE DOWN` error, which is what the alert rule searches for.

## Skills Demonstrated

- Deploying a **serverless Azure Function** and its supporting resources with **Terraform**
- Packaging **Linux** Python dependencies on a **Windows** machine and deploying with a zip package
- Writing check results to **Azure Table Storage** and logs to **Application Insights**
- Creating a **KQL log alert** that notifies an **action group** by email and SMS
- Testing a failure end to end, then detecting and correcting **configuration drift** with Terraform
- Troubleshooting quota limits, a missing function after deployment, notification delivery, and a blocked teardown

## Resources Deployed

| Item | Name | Notes |
|---|---|---|
| Resource group | `rg-uptime-shaunw1` | East US |
| Storage account | `stuptimeshaunw1` | Standard LRS, TLS 1.2 minimum; holds the `uptimechecks` table |
| Log Analytics workspace | `log-uptime-shaunw1` | PerGB2018, 30-day retention |
| Application Insights | `appi-uptime-shaunw1` | Workspace-based |
| Service plan | `asp-uptime-shaunw1` | Linux Consumption (Y1), **West US 2** |
| Function App | `func-uptime-shaunw1` | Python 3.11, **West US 2** |
| Action group | `ag-uptime-shaunw1` | Short name `uptimeag`, email + SMS |
| Log alert rule | `alert-uptime-shaunw1-site-down` | Sev 1, runs every 5 minutes, auto-resolves |
| Provider | `hashicorp/azurerm` | v4.81.0, from `~> 4.0` |

## Repository Layout

```text
lab08-uptime-monitor/
├── README.md
├── .gitignore
├── terraform/
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   └── terraform.tfvars.example
├── function_app/
│   ├── host.json
│   ├── requirements.txt
│   └── check_website/
│       ├── check_website.py
│       └── function.json
└── docs/
    └── screenshots/
```

I built this in one working folder. The Terraform files sit in their own folder here to match my other labs.

---

## Walkthrough

### Phase 1: Set up the project

Azure Functions only finds the code when the files sit in the right folders, so I created the full structure first: Terraform at the top, and the function's code and schedule together in `check_website`.

![Project folders and files created in PowerShell](./docs/screenshots/01-project-folder-and-files.png)

### Phase 2: Deploy the infrastructure

`terraform plan` showed **8 to add**:

![terraform plan: 8 to add](./docs/screenshots/02-terraform-plan-8-to-add.png)

The first `terraform apply` created six resources, then failed on the App Service plan:

![First terraform apply, ending in an error](./docs/screenshots/03-terraform-apply-first-attempt.png)

The status said **401 Unauthorized**, but the message underneath gave the real cause: my subscription's limit for Y1 (Consumption) instances was **0**, and the lab needed 1.

![Quota error: Current Limit (Y1 App Service instances) is 0](./docs/screenshots/04-quota-error-y1-limit-zero.png)

I moved only the service plan and Function App to **West US 2** and planned again. Terraform showed **2 to add, 0 to change, 0 to destroy**, so the six resources already built were left alone.

![Resource groups in the portal](./docs/screenshots/05-portal-resource-groups.png)

The Function App then came up on Python 3.11, connected to Application Insights. The portal also warns that Linux Consumption reaches end of life on September 30, 2028.

![Function App running Python 3.11](./docs/screenshots/06-function-app-overview.png)

### Phase 3: Deploy the Python code

The function runs on Linux and my PC runs Windows, so I had `pip` download the Linux builds of each library. Then I zipped the folder and checked the contents before uploading. `host.json` has to be at the top level of the zip.

![Contents of the deployment zip](./docs/screenshots/07-deployment-zip-contents.png)

### Phase 4: Prove it runs

Invocations at 7:50, 7:55 and 8:00 PM, exactly 5 minutes apart, with no errors:

![Three successful function invocations](./docs/screenshots/08-function-invocations-success.png)

"The function ran" only proves that the code finished. To confirm the site actually passed, I checked the saved rows. The times are in UTC, 6 hours ahead of Austin.

![PASS rows in Table Storage](./docs/screenshots/09-table-storage-pass-rows.png)

Application Insights showed the same results. I used the portal's built-in agent to run this query and summarize it:

![PASS traces in Application Insights](./docs/screenshots/10-app-insights-pass-traces.png)

```kusto
traces
| where timestamp > ago(30m)
| where message has "Check:" or message has "SITE DOWN"
| project timestamp, severityLevel, message
| order by timestamp desc
```

### Phase 5: Break it on purpose

You can't trust a monitor you've never seen fire. I changed `TARGET_URL` by hand to a site that doesn't exist:

![Changing TARGET_URL to a fake site](./docs/screenshots/11-simulate-outage-target-url.png)

The next failed check was recorded in the table:

![FAIL row in Table Storage](./docs/screenshots/12-table-storage-fail-row.png)

The text message arrived that night, but the email didn't. The function, logs and alert rule were clearly working, so I tested the **action group by itself**. On December 28, SMS returned `Success` and email returned `Unknown`. After I verified the email address on the portal's test screen, the next test email arrived:

![Action group test email delivered](./docs/screenshots/13-action-group-test-email.png)

I ran the outage again that same evening, December 28. I broke the target at about 7:59 PM, the test email above arrived at 8:04 PM, and the alert **fired at 8:09 PM**:

![Sev 1 alert in the Fired state](./docs/screenshots/14-alert-fired.png)

These are that evening's texts in order: two action group tests, then the real **Fired** and **Resolved** alerts.

![Text messages: tests, Fired, Resolved](./docs/screenshots/15-sms-test-fired-resolved.png)

### Phase 6: Fix the drift with Terraform

Changing the setting by hand meant Azure no longer matched the code, which is called **drift**. Terraform detected it and restored the correct URL: **0 added, 1 changed, 0 destroyed**.

![Terraform corrects the drift](./docs/screenshots/16-terraform-drift-fixed.png)

Once checks were healthy again, the alert **resolved itself at 8:40 PM**. The email subject shows 2:40 AM because it uses UTC.

![Resolved email from Azure Monitor](./docs/screenshots/17-alert-resolved-email.png)

### Phase 7: Clean up

The first `terraform destroy` stopped at the resource group, because it still held something Terraform hadn't created:

```text
Error: deleting Resource Group "rg-uptime-shaunw1": the Resource Group still contains Resources.

Terraform has detected that the following Resources still exist within the Resource Group:

* /subscriptions/<subscription-id>/resourceGroups/rg-uptime-shaunw1/providers/
  microsoft.insights/actiongroups/Application Insights Smart Detection
```

Azure had created that action group automatically alongside Application Insights. I deleted only that resource and ran `destroy` again:

![terraform destroy: 1 destroyed](./docs/screenshots/18-terraform-destroy-complete.png)

The count is **1** because only the resource group was left by then. `az group exists -n rg-uptime-shaunw1` returned `false`.

---

## Problems I Hit and How I Fixed Them

| # | Problem | Cause | Fix |
|---|---|---|---|
| 1 | `terraform apply` failed with **401 Unauthorized** on the service plan | A quota problem, not a permissions problem: the Y1 instance limit was 0 | Set the plan and Function App to West US 2 and applied again. Only 2 resources needed creating. |
| 2 | `Python was not found` when installing packages | The `python` command on my PC was only a Microsoft Store shortcut | Installed Python 3.11 to match the Function App's runtime |
| 3 | The function list was **empty** after the zip deploy | Azure's list of functions was out of date; the package itself was fine | Confirmed the zip layout, its 954 library files and the `WEBSITE_RUN_FROM_PACKAGE` setting, then synced the triggers. `check_website` appeared. |
| 4 | The alert text arrived but the **email never did** | The email address in the action group hadn't been verified | Tested the action group alone (SMS `Success`, email `Unknown`), verified the address in the portal, and tested again |
| 5 | `terraform destroy` was **blocked** | Azure had created the `Application Insights Smart Detection` action group outside Terraform's state | Deleted that one resource and reran `destroy`, leaving the provider's safety check on |

**The lesson:** find out which link is broken before changing anything. The error said "Unauthorized" but meant quota. The function looked missing, but the package was good. The email failed while the alert rule was working. Each time, testing one piece alone pointed to a small fix.

### Fixes applied to the lab guide

| Where | Problem in the guide | Fix |
|---|---|---|
| Runtime | Python 3.10, which is out of support | Python 3.11 |
| Packages | Installed Windows builds of the libraries | `pip` downloads `manylinux2014_x86_64` builds |
| `check_website.py` | The log line crashed when the site was down, because there was no response time | `int(response_ms or 0)` |
| `check_website.py` | Wrote a field named `Timestamp`, which Table Storage controls | Renamed to `CheckTimeUtc` |
| `main.tf` | A later `apply` would remove the setting that points to the deployed code | `ignore_changes` on `WEBSITE_RUN_FROM_PACKAGE` |
| Provider | azurerm 4.x needs a subscription ID | Read from `ARM_SUBSCRIPTION_ID`, so it never appears in the code |

---

## Run It Yourself

You need Terraform 1.5+, the Azure CLI, Python 3.11 and PowerShell. Run these from this lab's folder.

**1. Build the infrastructure**

```powershell
az login
$env:ARM_SUBSCRIPTION_ID = (az account show --query id -o tsv).Trim()

cd terraform
Copy-Item terraform.tfvars.example terraform.tfvars   # then fill in your own values
terraform init
terraform plan -out tfplan
terraform apply tfplan

$rg   = terraform output -raw resource_group_name
$func = terraform output -raw function_app_name
$sa   = terraform output -raw storage_account_name
cd ..
```

**2. Package and deploy the function**

```powershell
python -m pip install -r function_app\requirements.txt `
  --target "function_app\.python_packages\lib\site-packages" `
  --platform manylinux2014_x86_64 `
  --python-version 3.11 `
  --implementation cp `
  --only-binary=:all: `
  --upgrade

python -c "import shutil; shutil.make_archive('function_deploy', 'zip', 'function_app')"
az functionapp deployment source config-zip -g $rg -n $func --src function_deploy.zip
```

**3. Check the results after about 10 minutes**

```powershell
az storage entity query `
  --account-name $sa --table-name uptimechecks --auth-mode key `
  --filter "PartitionKey eq 'uptime'" `
  --query "items[].{Time:RowKey, Status:Status, Ms:ResponseMs, Error:ErrorDetail}" `
  -o table
```

**4. Clean up**

```powershell
cd terraform
terraform destroy
```

## Troubleshooting Reference

| Symptom | Likely cause | Fix |
|---|---|---|
| `401 Unauthorized` that mentions quota | Y1 limit is 0 in that region | Try another region for the plan and Function App, or request a quota increase |
| `Python was not found` | Microsoft Store shortcut | Install Python 3.11 and open a new window |
| Function list is empty after deploy | Stale trigger list, or a bad zip layout | Check that `host.json` is at the top of the zip, then sync the triggers (below) |
| SMS arrives but email doesn't | Email receiver not verified | Test the action group and verify the address |
| Alert disappears from the Alerts page | The page is filtered to **Fired** | Set **Alert condition** to **All** or **Resolved** |
| `destroy` says the resource group still contains resources | Smart Detection action group created by Azure | Delete it (below), then destroy again |

```powershell
# Sync the function triggers
$id = az functionapp show -g $rg -n $func --query id -o tsv
az rest --method post --url "https://management.azure.com$id/syncfunctiontriggers?api-version=2016-08-01"

# Remove the action group Azure created
az monitor action-group delete -g $rg -n "Application Insights Smart Detection"
```

## Key Concepts Recap

- **Serverless timer:** `0 */5 * * * *` runs the code every 5 minutes, with no server to manage.
- **Two severity scales:** the log's `severityLevel` 3 means "error" in Application Insights. The alert's Sev 1 is a separate scale in Azure Monitor.
- **Action groups decide who gets told.** They can be tested separately from the alert rule.
- **Drift** is when the real environment no longer matches the code. `terraform plan` shows it and `terraform apply` corrects it.
- **Terraform only manages what is in its state.** Anything Azure creates on its own has to be found and handled separately.

## What I Learned

- Read past the status code. The useful part of the 401 was in the message body.
- A successful deployment isn't proof that the code is running, and a successful run isn't proof that the check passed.
- Use two notification channels. When email failed, the text still got through.
- Test the notification path before you need it, not during an outage.

## What I'd Improve

- Move to the **Flex Consumption** plan, since Linux Consumption reaches end of life on September 30, 2028
- Make the function's region a **variable** instead of hard-coding West US 2 in two places
- Require **two failed checks in a row** before alerting, to avoid false alarms
- Send `SLOW` results to a **lower-severity alert**, because the current rule treats slow and down the same way
- Record **DNS failures** separately. My fake domain was logged as "Connection refused" because the code groups all connection errors together.
- Replace the storage account key with a **managed identity**

## Privacy

Screenshots are cropped and redacted. My subscription ID, email addresses and tenant domain are covered, and the real `terraform.tfvars` and state files are not in this repo.
