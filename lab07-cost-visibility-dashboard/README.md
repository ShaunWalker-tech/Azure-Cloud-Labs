# Lab 07: Azure Cost Visibility Dashboard

I built a cost watchdog for my Azure subscription: a **$200 monthly budget** that alerts at $50, $100, and $200, an **action group** that emails the owner and triggers a **Logic App**, the subscription's **activity log** flowing into **Log Analytics**, and a dashboard showing where the money goes. Everything except the Logic App's steps was built with Terraform.

The goal is a business outcome, not a list of services: **a business owner can see their Azure spend in plain categories and gets an email before the bill becomes a problem.** The dashboard proved it on real data: it showed that my Lab 06 migration cost **$182**, almost all of it from virtual machines, and that spending stopped the day I tore that lab down.

| | |
|---|---|
| **Difficulty** | Beginner |
| **Time** | About 2.5 hours (Dec 5, 2026, 5:45 PM to 8:05 PM), clean-up the next day |
| **Region** | Central US |
| **Concepts** | Cost Management budgets, action groups, Logic Apps, Log Analytics, diagnostic settings, Workbooks, Cost analysis, Terraform |

---

## Objective

Use Terraform to deploy a subscription-level budget with three alert thresholds, an action group, an empty Logic App, a Log Analytics workspace, and a diagnostic setting that sends the activity log to it. Then wire up the Logic App in the designer, prove the alerts work with a test, build a dashboard of resources and spend, and tear everything down.

## Architecture

```mermaid
flowchart LR
    CM["Cost Management<br/>(subscription spend)"] --> Budget["budget-cost-shaun<br/>$200/month<br/>alerts at $50 / $100 / $200"]
    Budget -->|threshold crossed| AG["ag-cost-alerts-shaun<br/>(action group)"]
    AG -->|email| Owner["Owner's inbox"]
    AG -->|la-webhook| LA["la-cost-alert-shaun<br/>HTTP trigger → Gmail"]
    LA -->|formatted email| Owner

    Sub["Subscription<br/>activity log"] -->|diag-sub-to-law| LAW["law-cost-shaun<br/>(Log Analytics)"]
    CM --> Dash["Cost analysis +<br/>Cost Visibility Dashboard"]
```

The pieces split into two kinds. The **resource group** holds the action group, Logic App, and Log Analytics workspace. The **budget** and the **diagnostic setting** live on the subscription itself, so they never show up inside the resource group. That difference caused my biggest mix-up in this lab (see Problems below).

## Skills Demonstrated

- Creating a **subscription-level budget** with Terraform, with three Actual-cost alert conditions
- Building a reusable **action group** and pointing budget alerts at it
- Building a **Logic App** (HTTP trigger + Gmail send email) and connecting it to the action group
- Testing alert delivery end to end with **Test action group** and the Logic App's **run history**
- Sending the subscription **activity log** to **Log Analytics** with a diagnostic setting, and querying it
- Building an **Azure Workbook** with an Azure Resource Graph query
- Reading **Cost analysis** by service, location, and resource group
- Debugging **scope** problems in Cost Management, and an OAuth **permission scope** error on a connector
- Cleaning up resources that live outside the resource group

## Resources Deployed

| Item | Name | Where it lives | Notes |
|---|---|---|---|
| Resource group | `rg-cost-dashboard-shaun` | Subscription | Central US |
| Log Analytics workspace | `law-cost-shaun` | Resource group | PerGB2018, 30-day retention |
| Action group | `ag-cost-alerts-shaun` | Resource group | Short name `costalerts`, email + Logic App |
| Logic App | `la-cost-alert-shaun` | Resource group | Consumption plan, 1 trigger, 1 action |
| Budget | `budget-cost-shaun` | **Subscription** | $200/month from Dec 1, 2026 |
| Diagnostic setting | `diag-sub-to-law` | **Subscription** | Administrative, Security, Policy logs |
| Gmail API connection | `gmail` | Resource group | Created by the Logic App designer, not Terraform |
| Workbook | Cost Visibility Dashboard | Resource group | Created in the portal |
| Provider | `hashicorp/azurerm` | | v3.117.1, pinned by `~> 3.0` |

The Terraform is in [`terraform/`](./terraform). Copy `terraform.tfvars.example` to `terraform.tfvars` and add your own email; the real tfvars and state files are git-ignored.

---

## Walkthrough

### Phase 1: Deploy with Terraform

Signed in with `az login` and confirmed the subscription:

![az login and az account show](./docs/screenshots/01-az-account-show.png)

Wrote `main.tf`, `variables.tf`, and `outputs.tf` in VS Code. The `terraform.tfvars` file holds the alert email and stays off GitHub.

![The four Terraform files in VS Code](./docs/screenshots/02-project-files-in-vs-code.png)

`terraform init` installed the azurerm provider (v3.117.1):

![terraform init](./docs/screenshots/03-terraform-init-success.png)

`terraform plan` showed **6 to add**. The `data "azurerm_subscription"` source doesn't count as a resource.

![terraform plan: 6 to add](./docs/screenshots/04-terraform-plan-6-to-add.png)

`terraform apply` built everything in about a minute. The Log Analytics workspace was the slowest at 45 seconds.

![terraform apply: 6 added](./docs/screenshots/05-terraform-apply-6-added.png)

### Phase 2: Check it in the portal

The resource group shows only three of the six resources: the action group, Logic App, and workspace.

![rg-cost-dashboard-shaun with three resources](./docs/screenshots/06-portal-rg-resources.png)

The budget lives on the subscription. Its three alert conditions are stored as percentages in Terraform (25%, 50%, 100%), and the portal shows them in dollars ($50, $100, $200), each pointing at the action group:

![Budget alert conditions at $50, $100, $200](./docs/screenshots/07-budget-alert-conditions-50-100-200.png)

The action group's email notification showed **Email verification: Pending**. I didn't realize what that meant until Phase 4.

![Action group with the email notification pending verification](./docs/screenshots/08-action-group-email-notification.png)

The diagnostic setting is also on the subscription, under **Monitor → Activity log → Export Activity Logs**:

![diag-sub-to-law sending to law-cost-shaun](./docs/screenshots/09-activity-log-diagnostic-setting.png)

### Phase 3: Wire up the Logic App

Terraform created the Logic App empty. In the designer I added the **When an HTTP request is received** trigger. Saving it generates the trigger URL, which contains a signature key, so it's blurred here.

![HTTP trigger in the Logic App designer](./docs/screenshots/10-logic-app-http-trigger.png)

Then a **Gmail → Send email (V2)** action. The lab guide uses Office 365 Outlook, which needs a work or school account, and mine is personal. The body is the trigger's **Body** as dynamic content, so the email carries the full alert.

![Trigger and Gmail send email action](./docs/screenshots/11-logic-app-gmail-send-email.png)

The Logic App shows **Enabled**, with 1 trigger and 1 action:

![Logic App overview, Enabled](./docs/screenshots/12-logic-app-enabled.png)

Finally, I added the Logic App to the action group as `la-webhook`, in the portal rather than with the guide's `az` command:

![Action group with the la-webhook Logic App action](./docs/screenshots/13-action-group-logic-app-action.png)

### Phase 4: Prove the alerts work

This lab spends pennies, and budgets only evaluate spend about once a day, so a real alert would never fire. Instead I used **Test action group** with the **Budget** sample payload:

![Test results: Logic App Success, Email Unknown](./docs/screenshots/14-action-group-test-results.png)

The Logic App reported **Success** and its email arrived with the full alert in the body, a sample budget alert in Azure's common alert schema:

![Logic App email with the budget alert JSON](./docs/screenshots/15-logic-app-alert-email.png)

Run history shows three successful runs, each under a second:

![Logic App run history: 3 Succeeded](./docs/screenshots/16-logic-app-run-history-succeeded.png)

The 7:44 PM run was one I started with **Run** in the designer. It sends no alert data, so that email arrived empty:

![Empty-body email from a manual Run](./docs/screenshots/17-logic-app-email-empty-body.png)

The direct email from the action group never arrived. Its status was **Unknown**, and the email address was still **Pending** verification (screenshot 08). See the Problems section.

To check the activity log was landing in Log Analytics, I queried `AzureActivity` in `law-cost-shaun`. I used the portal's **Observability Agent** to run the query and summarize operations by count. The top entries are exactly the work I'd just done: listing the trigger's callback URL, writing the action group, the Gmail connection, and the Logic App.

![AzureActivity operations by count in Log Analytics](./docs/screenshots/18-log-analytics-activity-query.png)

### Phase 5: The dashboard

In **Monitor → Workbooks** I added an Azure Resource Graph query that counts resources by group and type:

```kusto
resources
| summarize Resources = count() by resourceGroup, type
| order by resourceGroup asc
```

It even shows the Gmail API connection the designer created (`microsoft.web/connections`), which Terraform doesn't know about:

![Workbook query results](./docs/screenshots/19-workbook-resource-graph-query.png)
![Cost Visibility Dashboard saved](./docs/screenshots/20-workbook-saved.png)

A Workbook can't show spending directly, so the cost view comes from **Cost Management → Cost analysis**, scoped to the subscription. This is the screen a business owner actually needs:

![Cost analysis: $182.75 actual, $200 budget](./docs/screenshots/21-cost-analysis-subscription.png)
![Spend by service, location, and resource group](./docs/screenshots/22-cost-analysis-by-service-and-rg.png)

| What it showed (Nov 7 to Dec 6) | Amount |
|---|---|
| Total actual cost | $182.75 |
| Virtual Machines | $173.92 |
| rg-migrate-source-shaun (Lab 06) | $182.35 |
| rg-cost-dashboard-shaun (this lab) | $0.06 |

Almost all of the month's spend was Lab 06's two appliance VMs. The accumulated cost line goes flat after Nov 11, the day I tore Lab 06 down, which is visual proof the teardown worked. This lab cost **six cents**.

### Clean-up

I removed the Gmail API connection and the workbook in the portal first, because the azurerm provider won't delete a resource group that still holds resources Terraform didn't create. Then `terraform destroy` removed all six resources, including the subscription-level budget and diagnostic setting:

![terraform destroy: 6 destroyed](./docs/screenshots/23-terraform-destroy-6-destroyed.png)

Only `NetworkWatcherRG` remains:

![Resource groups: only NetworkWatcherRG](./docs/screenshots/24-portal-rg-deleted.png)

---

## ⚠️ Problems I Hit and How I Fixed Them

### Fixes I made to the lab guide before running it

| Where | Problem in the guide | Fix |
|---|---|---|
| Variables | Defaults to East US | Central US, to match my other labs |
| Budget | Passes the bare subscription ID; azurerm 3.x wants `/subscriptions/<id>` | `data "azurerm_subscription"` and its `.id` |
| Budget | `start_date` was March 2026 | `2026-12-01T00:00:00Z`, the first of the month I ran it |
| Outputs | `logic_app_callback_url` used `access_endpoint`, which isn't the trigger URL | Output names only; the trigger URL comes from the designer |
| Logic App | Office 365 Outlook needs a work or school account | Gmail connector |
| Action group | `az monitor action-group update` breaks in PowerShell on the URL's `&` characters | Added the Logic App action in the portal |
| Workbook | "Add metric → Cost Management" doesn't exist | Workbook shows resources; Cost analysis shows spend |

### Problems during the run

| # | Problem | Cause | Fix |
|---|---|---|---|
| 1 | The budget appeared to have no alert conditions, so I added them by hand | I was in Cost Management at the **billing account** scope ("Shaun Walker") and had opened an old budget called `MonthlyBudget`. The lab budget is at the **subscription** scope. | Switched scope to Azure subscription 1. `terraform plan` showed **no changes**, which proved Terraform had created the alerts correctly all along. |
| 2 | Found old budgets still active | `az consumption budget list` showed four leftover budgets from Lab 05 (`Monthly-Lab-Budget` ×2, `02`, `03`), plus `MonthlyBudget` at the billing scope | Budgets live on the subscription, so deleting Lab 05's resource group never removed them. Added a subscription-level check to my clean-up routine. |
| 3 | Gmail action failed: `403 Request had insufficient authentication scopes` | Google's consent screen lists permissions as unticked checkboxes, and the connection was authorized without "send email" | Re-authorized the API connection and granted the send permission |
| 4 | The action group's own email never arrived; the test showed **Unknown** | The email receiver was still **Pending** verification, so Azure wasn't delivering to it | Verified the Logic App path instead, which succeeded. Next time: confirm the verification email before testing. |
| 5 | One Logic App email arrived with an empty body | I clicked **Run** in the designer, which fires the trigger with no payload | Expected. The action group test sends the real sample alert (screenshot 15). |
| 6 | No "Add query" option in the workbook | The portal renamed it | **+ Add → Add data source + visualization** |
| 7 | Logic App designer showed a legacy-experience warning | Support for the legacy designer ends December 2026 | No action needed for the lab. Use the new experience next time. |

**The lesson:** scope matters everywhere in Azure. The same Cost Management page shows completely different budgets depending on the scope picker, and items scoped to the subscription (budgets, diagnostic settings) don't disappear when you delete a resource group. Problems 1 and 2 were both scope problems, and problem 2 is the same lesson as the Lab 05 policy that blocked me in Lab 06: clean-up has to include everything at the subscription level, not just resource groups.

---

## Notes and Decisions

- **Region:** Central US instead of the guide's East US, to match my other labs.
- **Terraform vs. portal:** Terraform built the six resources. The Logic App's steps, the Gmail connection, the action group's Logic App action, and the workbook were made in the portal, because the trigger URL only exists after the designer saves it. Running `terraform apply` again after that would remove the portal-added Logic App action.
- **Outputs print names, not IDs,** so apply output doesn't expose the subscription ID.
- **Testing:** the action group's Test button with the Budget sample is the only practical way to prove the alert path in a lab this cheap.
- **Log Analytics query:** I used the Observability Agent to run and summarize the `AzureActivity` query instead of typing the KQL by hand.
- **Old budgets:** the leftover Lab 05 budgets and `MonthlyBudget` aren't part of this lab's Terraform, so `terraform destroy` doesn't touch them.
- **Screenshots are redacted.** My subscription ID, tenant ID, tenant domain, email addresses, the Logic App trigger and workflow URLs, browser address bars, and profile photo are blurred.

## Troubleshooting Reference

| Symptom | Likely cause | Fix |
|---|---|---|
| Budget list is empty or shows the wrong budgets | Cost Management scope is the billing account, not the subscription | Click **Scope** and pick the subscription |
| Error parsing the subscription ID on the budget | Bare subscription ID passed | Use `data.azurerm_subscription.current.id` |
| `BudgetStartDateInvalid` | Start date isn't the first of a month | Set `start_date` to the first of the current month |
| Gmail: `403 insufficient authentication scopes` | Send permission not granted | Re-authorize the API connection and tick every permission |
| Office 365 Outlook sign-in fails | Personal Microsoft account | Use the Gmail or Outlook.com connector |
| Test shows email **Unknown**, no email arrives | Email receiver pending verification | Confirm the verification email, then **Resend** |
| Logic App email has an empty body | Triggered with **Run** instead of the action group | Use **Test action group** |
| `terraform plan` shows 1 to change after wiring the Logic App | Portal-added Logic App action on the action group | Don't apply, or re-add the action afterward |
| `terraform destroy` fails: resource group still contains resources | Gmail connection or workbook made in the portal | Delete them in the portal, then destroy again |

## Key Concepts Recap

- **A budget only alerts; it never stops spending.** Stopping resources automatically needs an action group that runs automation.
- **Actual vs. Forecasted alerts:** Actual fires after the money is spent. Forecasted fires when the trend predicts you'll cross the line.
- **Action groups are reusable notification lists.** Define who to tell once, and point any number of alerts at it.
- **A Logic App is a trigger plus actions.** Here: an HTTP request arrives, then Gmail sends a formatted email. The same pattern could post to Teams or open a ticket.
- **Diagnostic settings are the pipe into Log Analytics.** Without one, the workspace stays empty. The activity log tells you *why* costs changed; Cost analysis tells you *how much*.
- **Scope decides what you see.** Billing account, subscription, and resource group each show different budgets and costs.

## What I Learned

- The most useful output wasn't the alert; it was Cost analysis telling a clear story about where $182 went and that it stopped.
- When the portal and Terraform seem to disagree, `terraform plan` is the tie-breaker. "No changes" told me the problem was my view, not the infrastructure.
- Subscription-level leftovers pile up quietly. Four budgets from Lab 05 were still active a month later.
- OAuth consent screens can grant less than you think. A 403 about "scopes" means a permission wasn't granted, not that the sign-in failed.

## Possible Next Steps

- Add **Forecasted** alert conditions so the owner gets warned before the money is spent
- Add the Logic App action to the action group in Terraform with `logic_app_receiver`, so a re-apply doesn't remove it
- Format the Logic App email for a non-technical reader (budget name, amount spent, threshold) instead of raw JSON
- Add a Cost Management query to the workbook so spend and resources live on one dashboard
- Delete the leftover budgets and add a check for subscription-level resources to every lab's clean-up
