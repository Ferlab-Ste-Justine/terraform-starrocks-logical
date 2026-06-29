# About

This module manages the **logical security layer** of a [StarRocks](https://www.starrocks.io/)
cluster declaratively with Terraform: **users, roles and grants**. It is **agnostic to the
underlying infrastructure** — it does not know whether StarRocks runs on libvirt, OpenStack or
AWS. It only needs to reach a StarRocks frontend (FE) endpoint over the MySQL protocol
(port `9030`) and authenticate as an account that can manage accounts (typically `root`).

StarRocks speaks the MySQL wire protocol, so this module uses the
[`petoju/mysql`](https://registry.terraform.io/providers/petoju/mysql/latest) provider (an
actively maintained fork of the discontinued HashiCorp MySQL provider).

# Scope

## In scope (managed here)

- **Users** — created with a password supplied by the caller (write-only, not persisted in state).
- **Roles** — named roles, including role-to-role grants.
- **Grants**:
  - role memberships granted to users and to other roles,
  - default roles assigned to users,
  - object-level privilege grants (e.g. `SELECT`, `INSERT`, `ALTER`) on a database/table scope.

The reason this layer is in Terraform is **security drift**: users, roles and grants are exactly
where uncontrolled drift hurts. Keeping them declarative gives a reviewable, reproducible source
of truth.

## Out of scope (deliberately NOT managed here)

- **Catalogs** (external/iceberg/jdbc catalogs)
- **Databases, tables, views, materialized views**

These move at the **application rhythm**, not the security rhythm. Coupling them to this module
would force a Terraform apply on every schema change. They belong to **SQL migrations / GitOps**
managed alongside the application, not to this module.

# Networking prerequisite (important for CI)

The Terraform runner **must be able to reach the FE on `host:9030` over TLS**. StarRocks FE nodes
serve over SSL using an internal CA, and `ssl_force_secure_transport` may force clients to use TLS.
This module configures the provider with `tls = "custom"` and a `custom_tls { ca_cert = ... }`
block so the client connects over TLS and verifies the server against the provided CA.

Concretely, in CI this means the pipeline runner needs **network reachability into the StarRocks
VPC/network** — typically via a private runner, a bastion/SSM tunnel, or a peered network. A plain
internet-only GitHub Actions runner will not reach a private FE. Plan the runner placement
accordingly.

# Usage

```hcl
module "starrocks_logical" {
  source = "git::https://github.com/Ferlab-Ste-Justine/terraform-starrocks-logical.git?ref=v0.1.0"

  endpoint = {
    host    = module.starrocks_aws.fe_dns_name
    port    = 9030
    ca_cert = file("/opt/ca/starrocks/ca.crt")
  }

  root_credentials = {
    username = "root"
    password = data.aws_secretsmanager_secret_version.starrocks_root.secret_string
  }

  roles = {
    analyst = {}
    etl     = {}
    admin   = {
      granted_roles = ["analyst", "etl"]
    }
  }

  users = {
    alice = {
      password     = var.alice_password
      granted_roles = ["analyst"]
      default_role  = "analyst"
    }
    etl_service = {
      password     = var.etl_service_password
      granted_roles = ["etl"]
    }
  }

  privilege_grants = {
    analyst_read_warehouse = {
      role       = "analyst"
      database   = "warehouse"
      privileges = ["SELECT"]
    }
    etl_write_warehouse = {
      role       = "etl"
      database   = "warehouse"
      privileges = ["SELECT", "INSERT", "ALTER"]
    }
  }
}
```

The `endpoint.host` is meant to be wired from an infrastructure variant's `fe_dns_name` output
(e.g. `terraform-aws-starrocks-s3-poc`, `terraform-libvirt-starrocks-server`). The
`root_credentials.password` is supplied by the caller from its own secret store (AWS Secrets
Manager, Vault, etcd). This module **consumes** the secret value; it does not create or store the
secret itself.

# Inputs

## `endpoint`

| Field     | Type     | Default | Description                                                                 |
|-----------|----------|---------|-----------------------------------------------------------------------------|
| `host`    | string   | —       | FE hostname, typically the `fe_dns_name` of an infrastructure variant.      |
| `port`    | number   | `9030`  | FE MySQL-protocol port.                                                     |
| `ca_cert` | string   | —       | CA used to verify the FE TLS certificate. PEM value (`-----BEGIN ...`) or filesystem path. |

## `root_credentials` (sensitive)

| Field      | Type   | Default | Description                                                        |
|------------|--------|---------|--------------------------------------------------------------------|
| `username` | string | `root`  | Account used to manage users/roles/grants.                         |
| `password` | string | —       | Password for that account, supplied from the caller's secret store. |

## `roles`

Map keyed by role name.

| Field           | Type         | Default | Description                          |
|-----------------|--------------|---------|--------------------------------------|
| `granted_roles` | list(string) | `[]`    | Other roles granted to this role.    |

## `users` (sensitive)

Map keyed by user name.

| Field           | Type         | Default  | Description                                                       |
|-----------------|--------------|----------|-------------------------------------------------------------------|
| `host`          | string       | `%`      | Source host for the user. `%` means any host.                     |
| `password`      | string       | —        | Password supplied from the caller's secret store (write-only).    |
| `auth_plugin`   | string       | `null`   | Optional authentication plugin.                                   |
| `tls_option`    | string       | `NONE`   | TLS requirement for the user's own connections.                   |
| `default_role`  | string       | `null`   | Role activated by default on login.                               |
| `granted_roles` | list(string) | `[]`     | Roles granted to this user.                                       |

## `privilege_grants`

Map keyed by a caller-chosen identifier. Exactly one of `user` or `role` per entry.

| Field        | Type         | Default | Description                                         |
|--------------|--------------|---------|-----------------------------------------------------|
| `user`       | string       | `null`  | Target user. Mutually exclusive with `role`.        |
| `host`       | string       | `%`     | Host of the target user.                            |
| `role`       | string       | `null`  | Target role. Mutually exclusive with `user`.        |
| `database`   | string       | `*`     | Database scope.                                     |
| `table`      | string       | `*`     | Table scope.                                        |
| `privileges` | list(string) | —       | Privileges to grant (e.g. `SELECT`, `INSERT`).      |
| `with_grant` | bool         | `false` | Whether the grantee may re-grant these privileges.  |

# Outputs

| Output                 | Description                                          |
|------------------------|------------------------------------------------------|
| `role_names`           | Names of the managed roles.                          |
| `user_names`           | Names of the managed users.                          |
| `privilege_grant_keys` | Keys of the managed privilege grants.                |

# Provider reference

- Provider: [`petoju/mysql`](https://registry.terraform.io/providers/petoju/mysql/latest) (pinned `= 3.0.94`).
- TLS: [`custom_tls`](https://registry.terraform.io/providers/petoju/mysql/latest/docs#custom_tls) block with `ca_cert`.
- Resources: `mysql_user`, `mysql_role`, `mysql_grant`, `mysql_default_roles`.
