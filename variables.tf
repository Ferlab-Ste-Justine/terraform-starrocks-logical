variable "endpoint" {
  description = "StarRocks frontend (FE) endpoint reachable over the MySQL protocol. The host is typically the fe_dns_name output of an infrastructure variant (libvirt/openstack/aws). The FE serves over TLS, so a CA certificate is required to verify the server."
  type = object({
    host    = string
    port    = optional(number, 9030)
    ca_cert = string
  })

  validation {
    condition     = length(trimspace(var.endpoint.host)) > 0
    error_message = "endpoint.host must not be empty."
  }

  validation {
    condition     = var.endpoint.port > 0 && var.endpoint.port <= 65535
    error_message = "endpoint.port must be a valid TCP port."
  }

  validation {
    condition     = length(trimspace(var.endpoint.ca_cert)) > 0
    error_message = "endpoint.ca_cert must not be empty. The StarRocks FE serves over TLS and the CA is required to verify it. Pass the CA certificate value (PEM beginning with -----BEGIN) or a filesystem path."
  }
}

variable "root_credentials" {
  description = "Credentials of a StarRocks account with privileges to manage users, roles and grants (typically root). The value is supplied by the caller, sourced from its own secret store (Secrets Manager / Vault / etcd). This module never persists the secret itself, only consumes the value."
  type = object({
    username = optional(string, "root")
    password = string
  })
  sensitive = true

  validation {
    condition     = length(trimspace(var.root_credentials.username)) > 0
    error_message = "root_credentials.username must not be empty."
  }
}

variable "roles" {
  description = "Roles to manage declaratively in StarRocks. Each entry is keyed by role name."
  type = map(object({
    granted_roles = optional(list(string), [])
  }))
  default = {}

  validation {
    condition     = alltrue([for name in keys(var.roles) : length(trimspace(name)) > 0])
    error_message = "role names must not be empty."
  }
}

variable "users" {
  description = "Users to manage declaratively in StarRocks. Each entry is keyed by user name. The host defaults to '%' (any host), which matches typical StarRocks usage where access is gated at the network layer. Passwords are supplied by the caller from its own secret store and are write-only (not persisted in Terraform state)."
  type = map(object({
    host          = optional(string, "%")
    password      = string
    auth_plugin   = optional(string, null)
    tls_option    = optional(string, "NONE")
    default_role  = optional(string, null)
    granted_roles = optional(list(string), [])
  }))
  default = {}

  validation {
    condition     = alltrue([for name in keys(var.users) : length(trimspace(name)) > 0])
    error_message = "user names must not be empty."
  }
}

variable "privilege_grants" {
  description = "Privilege grants applied to users or roles. Each entry is keyed by a caller-chosen identifier. Exactly one of user or role must be set on each entry. Privileges are granted on a database/table scope (defaults to all). Use this for object-level privileges such as SELECT, INSERT, ALTER."
  type = map(object({
    user       = optional(string, null)
    host       = optional(string, "%")
    role       = optional(string, null)
    database   = optional(string, "*")
    table      = optional(string, "*")
    privileges = list(string)
    with_grant = optional(bool, false)
  }))
  default = {}

  validation {
    condition = alltrue([
      for grant in values(var.privilege_grants) :
      (grant.user != null) != (grant.role != null)
    ])
    error_message = "each privilege_grants entry must set exactly one of user or role."
  }

  validation {
    condition     = alltrue([for grant in values(var.privilege_grants) : length(grant.privileges) > 0])
    error_message = "each privilege_grants entry must list at least one privilege."
  }
}
