output "app_name" {
  description = "The review app's name (the pipeline's deploy and smoke test)."
  value       = azurerm_linux_web_app.review.name
}

output "app_hostname" {
  description = "The review app's default host name."
  value       = azurerm_linux_web_app.review.default_hostname
}
