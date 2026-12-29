terraform {
  required_version = ">= 1.5.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

# Subscription ID comes from $env:ARM_SUBSCRIPTION_ID (Step 5).
provider "azurerm" {
  features {}
}

locals {
  prefix = "uptime-${var.yourname}"
}

resource "azurerm_resource_group" "rg" {
  name     = "rg-${local.prefix}"
  location = var.location
  tags     = var.tags
}

# The Function needs this to run; your results table lives here too.
resource "azurerm_storage_account" "sa" {
  name                     = "stuptime${var.yourname}"
  resource_group_name      = azurerm_resource_group.rg.name
  location                 = azurerm_resource_group.rg.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  min_tls_version          = "TLS1_2"
  tags                     = var.tags
}

resource "azurerm_log_analytics_workspace" "law" {
  name                = "log-${local.prefix}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = var.tags
}

resource "azurerm_application_insights" "appi" {
  name                = "appi-${local.prefix}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  workspace_id        = azurerm_log_analytics_workspace.law.id
  application_type    = "web"
  tags                = var.tags
}

# Y1 = Consumption plan: pay per run.
resource "azurerm_service_plan" "plan" {
  name                = "asp-${local.prefix}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = "West US 2"
  os_type             = "Linux"
  sku_name            = "Y1"
  tags                = var.tags
}

resource "azurerm_linux_function_app" "func" {
  name                       = "func-${local.prefix}"
  resource_group_name        = azurerm_resource_group.rg.name
  location                   = "West US 2"
  service_plan_id            = azurerm_service_plan.plan.id
  storage_account_name       = azurerm_storage_account.sa.name
  storage_account_access_key = azurerm_storage_account.sa.primary_access_key

  site_config {
    application_insights_connection_string = azurerm_application_insights.appi.connection_string
    application_stack {
      python_version = "3.11"
    }
  }

  app_settings = {
    TARGET_URL                     = var.target_url
    SCM_DO_BUILD_DURING_DEPLOYMENT = "false" # we ship packages in the zip
    ENABLE_ORYX_BUILD              = "false"
  }

  # Step 6's zip deploy adds WEBSITE_RUN_FROM_PACKAGE. Don't let
  # a later apply remove it, or the code vanishes.
  lifecycle {
    ignore_changes = [
      app_settings["WEBSITE_RUN_FROM_PACKAGE"],
      tags["hidden-link: /app-insights-resource-id"],
    ]
  }

  tags = var.tags
}

resource "azurerm_monitor_action_group" "ag" {
  name                = "ag-${local.prefix}"
  resource_group_name = azurerm_resource_group.rg.name
  short_name          = "uptimeag" # 12 characters max; shows in texts

  email_receiver {
    name                    = "email-owner"
    email_address           = var.alert_email
    use_common_alert_schema = true
  }

  # Azure wants country code and number apart: +15125550100 -> 1 + 5125550100
  sms_receiver {
    name         = "sms-owner"
    country_code = "1"
    phone_number = trimprefix(var.alert_phone, "+1")
  }

  tags = var.tags
}

resource "azurerm_monitor_scheduled_query_rules_alert_v2" "site_down" {
  name                 = "alert-${local.prefix}-site-down"
  resource_group_name  = azurerm_resource_group.rg.name
  location             = azurerm_resource_group.rg.location
  description          = "Fires when check_website logs SITE DOWN"
  scopes               = [azurerm_application_insights.appi.id]
  severity             = 1
  evaluation_frequency = "PT5M"
  window_duration      = "PT5M"

  criteria {
    query                   = <<-QUERY
      traces
      | where severityLevel >= 3
      | where message has "SITE DOWN"
    QUERY
    time_aggregation_method = "Count"
    operator                = "GreaterThan"
    threshold               = 0

    failing_periods {
      minimum_failing_periods_to_trigger_alert = 1
      number_of_evaluation_periods             = 1
    }
  }

  auto_mitigation_enabled = true # sends a "resolved" notice when the site is back
  skip_query_validation   = true # traces table is empty until the first run

  action {
    action_groups = [azurerm_monitor_action_group.ag.id]
  }

  tags = var.tags
}