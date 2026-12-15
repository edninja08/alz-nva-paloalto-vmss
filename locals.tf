locals {
  component_name      = "${var.app_short_name}-${var.location}-${var.environment}"
  resource_group_name = coalesce(var.resource_group_name, "rg-nva-${local.component_name}")

  panos_admin_password = sensitive(coalesce(var.panos_admin_password, try(random_password.panos_admin[0].result, null)))

  # Microsoft MANA opt-out requires the exact tag key LegacyVMNVA with an empty value
  # while running PAN-OS < 12.1.5 on MANA-eligible VM series such as Dsv5 (valid through May 31, 2027).
  vmss_tags = merge(
    var.tags,
    var.enable_legacy_vm_nva_tag ? { LegacyVMNVA = "" } : {}
  )

  panorama_bootstrap_options = merge(
    var.panorama.server_ip != null ? { "panorama-server" = var.panorama.server_ip } : {},
    var.panorama.device_group != null ? { "dgname" = var.panorama.device_group } : {},
    var.panorama.template_stack != null ? { "tplname" = var.panorama.template_stack } : {},
    var.panos_vm_auth_key != null ? { "vm-auth-key" = var.panos_vm_auth_key } : {}
  )

  merged_bootstrap_options = merge(var.bootstrap_options, local.panorama_bootstrap_options)

  bootstrap_options_string = length(local.merged_bootstrap_options) > 0 ? sensitive(join(";", [
    for key in sort(keys(local.merged_bootstrap_options)) : "${key}=${local.merged_bootstrap_options[key]}"
  ])) : null

  health_probes = {
    panos_health = {
      name                = var.health_probe.name
      protocol            = var.health_probe.protocol
      port                = var.health_probe.port
      interval_in_seconds = var.health_probe.interval_in_seconds
      probe_threshold     = var.health_probe.probe_threshold
      request_path        = var.health_probe.protocol != "Tcp" ? var.health_probe.request_path : null
    }
  }

  internal_lb_frontend_ips = {
    ha_ports = {
      name               = "fe-int-${local.component_name}"
      subnet_id          = data.azurerm_subnet.trust.id
      private_ip_address = var.internal_lb_private_ip_address
      in_rules = {
        ha_ports = {
          name                = "rule-ha-ports"
          protocol            = "All"
          port                = 0
          floating_ip         = true
          session_persistence = "SourceIPProtocol"
          health_probe_key    = "panos_health"
        }
      }
    }
  }

  external_lb_frontend_ips = {
    inbound = {
      name             = "fe-ext-${local.component_name}"
      create_public_ip = true
      public_ip_name   = "pip-slb-ext-${local.component_name}"
      in_rules = {
        for rule_key, rule in var.external_lb_inbound_rules : rule_key => {
          name                    = rule.name
          protocol                = rule.protocol
          port                    = rule.port
          backend_port            = rule.backend_port
          floating_ip             = rule.floating_ip
          session_persistence     = rule.session_persistence
          idle_timeout_in_minutes = rule.idle_timeout_in_minutes
          health_probe_key        = "panos_health"
        }
      }
    }
  }

  mgmt_interface = {
    name      = "nic-${local.component_name}-mgmt"
    subnet_id = data.azurerm_subnet.mgmt.id
    ip_configurations = {
      primary = {
        name             = "ipcfg-mgmt"
        primary          = true
        create_public_ip = false
      }
    }
  }

  untrust_interface = {
    name                = "nic-${local.component_name}-untrust"
    subnet_id           = data.azurerm_subnet.untrust.id
    lb_backend_pool_ids = var.enable_external_load_balancer ? [module.lb_external[0].backend_pool_id] : []
    ip_configurations = {
      primary = {
        name             = "ipcfg-untrust"
        primary          = true
        create_public_ip = false
      }
    }
  }

  trust_interface = {
    name                = "nic-${local.component_name}-trust"
    subnet_id           = data.azurerm_subnet.trust.id
    lb_backend_pool_ids = [module.lb_internal.backend_pool_id]
    ip_configurations = {
      primary = {
        name             = "ipcfg-trust"
        primary          = true
        create_public_ip = false
      }
    }
  }

  # Interface index 0 is always PAN-OS eth0 (mgmt). Dataplane order matches Panorama template.
  vmss_interfaces = var.dataplane_interface_order == "untrust_first" ? [
    local.mgmt_interface,
    local.untrust_interface,
    local.trust_interface,
    ] : [
    local.mgmt_interface,
    local.trust_interface,
    local.untrust_interface,
  ]
}
