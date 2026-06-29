locals {
  user_role_grants = {
    for name, user in var.users :
    name => user
    if length(user.granted_roles) > 0
  }

  role_role_grants = {
    for name, role in var.roles :
    name => role
    if length(role.granted_roles) > 0
  }

  user_default_roles = {
    for name, user in var.users :
    name => user
    if user.default_role != null
  }
}

resource "mysql_role" "managed" {
  for_each = var.roles

  name = each.key
}

resource "mysql_user" "managed" {
  for_each = var.users

  user               = each.key
  host               = each.value.host
  plaintext_password = sensitive(each.value.password)
  auth_plugin        = each.value.auth_plugin
  tls_option         = each.value.tls_option

  depends_on = [mysql_role.managed]
}

resource "mysql_grant" "user_roles" {
  for_each = local.user_role_grants

  user  = mysql_user.managed[each.key].user
  host  = mysql_user.managed[each.key].host
  roles = each.value.granted_roles

  depends_on = [mysql_role.managed]
}

resource "mysql_grant" "role_roles" {
  for_each = local.role_role_grants

  role  = mysql_role.managed[each.key].name
  roles = each.value.granted_roles

  depends_on = [mysql_role.managed]
}

resource "mysql_default_roles" "user_defaults" {
  for_each = local.user_default_roles

  user  = mysql_user.managed[each.key].user
  host  = mysql_user.managed[each.key].host
  roles = [each.value.default_role]

  depends_on = [mysql_grant.user_roles]
}

resource "mysql_grant" "privileges" {
  for_each = var.privilege_grants

  user       = each.value.user != null ? mysql_user.managed[each.value.user].user : null
  host       = each.value.user != null ? mysql_user.managed[each.value.user].host : null
  role       = each.value.role != null ? mysql_role.managed[each.value.role].name : null
  database   = each.value.database
  table      = each.value.table
  privileges = each.value.privileges
  grant      = each.value.with_grant
}
