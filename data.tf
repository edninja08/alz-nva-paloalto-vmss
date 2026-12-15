data "azurerm_subnet" "mgmt" {
  name                 = var.mgmt_subnet_name
  virtual_network_name = var.hub_virtual_network_name
  resource_group_name  = var.hub_resource_group_name
}

data "azurerm_subnet" "untrust" {
  name                 = var.untrust_subnet_name
  virtual_network_name = var.hub_virtual_network_name
  resource_group_name  = var.hub_resource_group_name
}

data "azurerm_subnet" "trust" {
  name                 = var.trust_subnet_name
  virtual_network_name = var.hub_virtual_network_name
  resource_group_name  = var.hub_resource_group_name
}
