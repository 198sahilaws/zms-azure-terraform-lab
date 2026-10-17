output "zone_id" {
  description = "Private DNS zone ID."
  value       = azurerm_private_dns_zone.this.id
}

output "zone_name" {
  description = "Private DNS zone name."
  value       = azurerm_private_dns_zone.this.name
}

output "a_record_fqdns" {
  description = "FQDNs of the extra A records."
  value       = { for k, r in azurerm_private_dns_a_record.this : k => r.fqdn }
}
