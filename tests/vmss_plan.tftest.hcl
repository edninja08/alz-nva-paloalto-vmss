mock_provider "azurerm" {
  mock_data "azurerm_subnet" {
    defaults = {
      id = "/subscriptions/6f05eb73-cfa6-4227-8b75-9f317e8048dd/resourceGroups/rg-hub-centralus/providers/Microsoft.Network/virtualNetworks/vnet-hub-centralus/subnets/subnet-mock"
    }
  }
}

mock_provider "random" {}

run "plan_default_lab_vmss" {
  command = plan

  assert {
    condition     = azurerm_resource_group.nva.name == "rg-nva-panfw-centralus-lab"
    error_message = "Expected resource group name rg-nva-panfw-centralus-lab"
  }

  assert {
    condition     = length(azurerm_marketplace_agreement.panos) == 1
    error_message = "Expected azurerm_marketplace_agreement to be planned by default"
  }

  assert {
    condition     = module.lb_internal.frontend_ip_configs["ha_ports"] == "10.0.0.4"
    error_message = "Expected Internal LB frontend IP to be static 10.0.0.4"
  }

  assert {
    condition     = length(module.lb_external) == 1
    error_message = "Expected External LB to be planned when enable_external_load_balancer is true"
  }

  assert {
    condition     = module.vmss.scale_set_name == "vmss-panfw-centralus-lab"
    error_message = "Expected VMSS name vmss-panfw-centralus-lab"
  }

  assert {
    condition     = local.vmss_tags["LegacyVMNVA"] == ""
    error_message = "Expected LegacyVMNVA='' tag on VMSS for MANA opt-out"
  }

  assert {
    condition     = local.vmss_interfaces[0].name == "nic-panfw-centralus-lab-mgmt"
    error_message = "Expected index 0 interface to be management (eth0)"
  }

  assert {
    condition     = local.vmss_interfaces[0].ip_configurations["primary"].create_public_ip == false
    error_message = "Expected management NIC to remain private-only with no Public IP"
  }

  assert {
    condition     = local.vmss_interfaces[1].name == "nic-panfw-centralus-lab-untrust" && local.vmss_interfaces[2].name == "nic-panfw-centralus-lab-trust"
    error_message = "Expected default dataplane order untrust (eth1/1) then trust (eth1/2)"
  }
}

run "plan_internal_lb_only_with_panorama_and_trust_first" {
  command = plan

  variables {
    enable_external_load_balancer = false
    dataplane_interface_order     = "trust_first"
    panorama = {
      server_ip      = "10.100.10.20"
      device_group   = "DG-Azure-Test"
      template_stack = "TS-Azure-Test"
    }
    panos_vm_auth_key = "001122334455667"
  }

  assert {
    condition     = length(module.lb_external) == 0
    error_message = "Expected External LB to be skipped when enable_external_load_balancer is false"
  }

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.lb_external) == 0
    error_message = "Expected External LB diagnostic setting to be skipped when External LB is disabled"
  }

  assert {
    condition     = local.vmss_interfaces[1].name == "nic-panfw-centralus-lab-trust" && local.vmss_interfaces[2].name == "nic-panfw-centralus-lab-untrust"
    error_message = "Expected trust_first dataplane order trust (eth1/1) then untrust (eth1/2)"
  }

  assert {
    condition     = length(local.vmss_interfaces[2].lb_backend_pool_ids) == 0
    error_message = "Expected untrust interface to have no LB backend pool when External LB is disabled"
  }

  assert {
    condition     = local.merged_bootstrap_options["panorama-server"] == "10.100.10.20" && local.merged_bootstrap_options["dgname"] == "DG-Azure-Test" && local.merged_bootstrap_options["tplname"] == "TS-Azure-Test"
    error_message = "Expected Panorama bootstrap options to be merged into custom_data"
  }
}
