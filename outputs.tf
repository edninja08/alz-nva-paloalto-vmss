output "resource_group_name" {
  description = "Name of the resource group containing the Palo Alto VMSS and load balancers."
  value       = azurerm_resource_group.nva.name
}

output "scale_set_name" {
  description = "Name of the deployed Palo Alto Flexible VMSS."
  value       = module.vmss.scale_set_name
}

output "internal_load_balancer_id" {
  description = "Resource ID of the Internal Standard Load Balancer."
  value       = module.lb_internal.id
}

output "internal_load_balancer_private_ip" {
  description = "Static private frontend IP of the Internal Standard Load Balancer (matches ALZ hub_router_ip_address)."
  value       = module.lb_internal.frontend_ip_configs["ha_ports"]
}

output "external_load_balancer_id" {
  description = "Resource ID of the External Standard Load Balancer (null when disabled)."
  value       = try(module.lb_external[0].id, null)
}

output "external_load_balancer_public_ip" {
  description = "Static public frontend IP of the External Standard Load Balancer (null when disabled)."
  value       = try(module.lb_external[0].frontend_ip_configs["inbound"], null)
}

output "panos_admin_username" {
  description = "Initial PAN-OS administrator username."
  value       = module.vmss.username
}

output "panos_admin_password" {
  description = "Initial PAN-OS administrator password (auto-generated if TF_VAR_panos_admin_password was not supplied)."
  value       = module.vmss.password
  sensitive   = true
}
