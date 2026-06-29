output "role_names" {
  description = "Names of the StarRocks roles managed by this module."
  value       = [for role in mysql_role.managed : role.name]
}

output "user_names" {
  description = "Names of the StarRocks users managed by this module."
  value       = [for user in mysql_user.managed : user.user]
}

output "privilege_grant_keys" {
  description = "Keys of the privilege grants managed by this module."
  value       = keys(mysql_grant.privileges)
}
