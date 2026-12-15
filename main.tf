resource "azurerm_resource_group" "nva" {
  name     = local.resource_group_name
  location = var.location
  tags     = var.tags
}

# One-time Azure Marketplace legal terms acceptance on the Connectivity subscription.
# Protected with prevent_destroy so a terraform destroy never cancels the subscription agreement.
resource "azurerm_marketplace_agreement" "panos" {
  count = var.accept_marketplace_terms ? 1 : 0

  publisher = var.panos_image.publisher
  offer     = var.panos_image.offer
  plan      = var.panos_image.sku

  lifecycle {
    prevent_destroy = true
  }
}

resource "random_password" "panos_admin" {
  count = var.panos_admin_password == null && !var.disable_password_authentication ? 1 : 0

  length           = 20
  min_lower        = 4
  min_upper        = 4
  min_numeric      = 4
  min_special      = 2
  override_special = "_%@!#-"
}

resource "azurerm_key_vault_secret" "panos_admin_password" {
  count = var.key_vault_id != null && var.store_password_in_key_vault && !var.disable_password_authentication ? 1 : 0

  name         = "${local.component_name}-admin-password"
  value        = local.panos_admin_password
  key_vault_id = var.key_vault_id
  tags         = var.tags
}

# Internal Standard Load Balancer in trust subnet (next hop for ALZ hub, spoke, and GatewaySubnet UDRs)
module "lb_internal" {
  source  = "PaloAltoNetworks/swfw-modules/azurerm//modules/loadbalancer"
  version = "3.6.1"

  name                = "slb-int-${local.component_name}"
  resource_group_name = azurerm_resource_group.nva.name
  region              = var.location
  zones               = var.zones
  backend_name        = "bepool-trust-${var.app_short_name}"
  health_probes       = local.health_probes
  frontend_ips        = local.internal_lb_frontend_ips
  tags                = var.tags
}

# Optional External Standard Load Balancer in front of untrust subnet (inbound Internet traffic)
module "lb_external" {
  source  = "PaloAltoNetworks/swfw-modules/azurerm//modules/loadbalancer"
  version = "3.6.1"
  count   = var.enable_external_load_balancer ? 1 : 0

  name                = "slb-ext-${local.component_name}"
  resource_group_name = azurerm_resource_group.nva.name
  region              = var.location
  zones               = var.zones
  backend_name        = "bepool-untrust-${var.app_short_name}"
  health_probes       = local.health_probes
  frontend_ips        = local.external_lb_frontend_ips
  tags                = var.tags
}

# Zone-redundant Palo Alto VM-Series Virtual Machine Scale Set (Flexible orchestration).
# Note: Subnet-level NSGs belong in the ALZ Platform repository because swfw-modules//modules/vmss
# does not expose NIC-level NSGs and ALZ owns the hub subnets.
module "vmss" {
  source  = "PaloAltoNetworks/swfw-modules/azurerm//modules/vmss"
  version = "3.6.1"

  depends_on = [azurerm_marketplace_agreement.panos]

  name                = "vmss-${local.component_name}"
  resource_group_name = azurerm_resource_group.nva.name
  region              = var.location
  tags                = local.vmss_tags

  authentication = {
    username                        = var.panos_admin_username
    password                        = var.disable_password_authentication ? null : local.panos_admin_password
    disable_password_authentication = var.disable_password_authentication
    ssh_keys                        = var.panos_ssh_public_keys
  }

  image = {
    publisher               = var.panos_image.publisher
    offer                   = var.panos_image.offer
    sku                     = var.panos_image.sku
    version                 = var.panos_image.version
    enable_marketplace_plan = var.panos_image.enable_marketplace_plan
  }

  virtual_machine_scale_set = {
    orchestration_type          = "Flexible"
    size                        = var.vm_size
    zones                       = var.vmss_zones
    platform_fault_domain_count = var.platform_fault_domain_count
    disk_type                   = var.os_disk_type
    accelerated_networking      = var.accelerated_networking
    encryption_at_host_enabled  = var.encryption_at_host_enabled
    enable_boot_diagnostics     = var.enable_boot_diagnostics
    identity_type               = "UserAssigned"
    bootstrap_options           = local.bootstrap_options_string
  }

  interfaces                = local.vmss_interfaces
  logging_disks             = var.logging_disks
  autoscaling_configuration = var.autoscaling_configuration
  autoscaling_profiles      = var.autoscaling_profiles
}

resource "azurerm_monitor_diagnostic_setting" "lb_internal" {
  count = var.log_analytics_workspace_id != null ? 1 : 0

  name                       = "diag-slb-int-${local.component_name}"
  target_resource_id         = module.lb_internal.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category_group = "allLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

resource "azurerm_monitor_diagnostic_setting" "lb_external" {
  count = var.enable_external_load_balancer && var.log_analytics_workspace_id != null ? 1 : 0

  name                       = "diag-slb-ext-${local.component_name}"
  target_resource_id         = module.lb_external[0].id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category_group = "allLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}
