# Names only, so apply output doesn't print the subscription ID.
output "resource_group_name" {
  value = azurerm_resource_group.main.name
}

output "log_analytics_workspace_name" {
  value = azurerm_log_analytics_workspace.main.name
}

output "logic_app_name" {
  value = azurerm_logic_app_workflow.cost_alert.name
}

output "action_group_name" {
  value = azurerm_monitor_action_group.email_alerts.name
}
