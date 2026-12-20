resource "vault_mount" "database" {
  path = "database"
  type = "database"
}

# Aucune rotation du mot de passe de vault_admin, comme le demande l'énoncé :
# la rotation automatique n'existe qu'en version Enterprise et n'est pas
# activée, et `rotate-root` n'est jamais appelé.
resource "vault_database_secret_backend_connection" "cockroachdb" {
  backend           = vault_mount.database.path
  name              = var.database_name
  allowed_roles     = ["ro"]
  verify_connection = true

  # CockroachDB parle le protocole PostgreSQL. Il n'accepte l'authentification
  # par mot de passe qu'en TLS, d'où sslmode=require.
  postgresql {
    connection_url = "postgresql://{{username}}:{{password}}@${var.database_host}:${var.database_port}/${var.database_name}?sslmode=require"
    username       = var.vault_admin_user
    password       = var.vault_admin_password
  }
}

resource "vault_database_secret_backend_role" "readonly" {
  backend     = vault_mount.database.path
  name        = "ro"
  db_name     = vault_database_secret_backend_connection.cockroachdb.name
  default_ttl = 3600
  max_ttl     = 86400

  creation_statements = [
    "CREATE ROLE \"{{name}}\" WITH LOGIN PASSWORD '{{password}}' VALID UNTIL '{{expiration}}';",
    "GRANT CONNECT ON DATABASE ${var.database_name} TO \"{{name}}\";",
    "GRANT USAGE ON SCHEMA public TO \"{{name}}\";",
    "GRANT SELECT ON ALL TABLES IN SCHEMA public TO \"{{name}}\";",
    "ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO \"{{name}}\";",
  ]

  # Écart avec l'énoncé : sans la révocation du privilège par défaut accordé à
  # la création, DROP ROLE échoue (SQLSTATE 2BP01, CockroachDB comme
  # PostgreSQL) et chaque identifiant expiré resterait un rôle en base.
  revocation_statements = [
    "REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM \"{{name}}\";",
    "ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE SELECT ON TABLES FROM \"{{name}}\";",
    "REVOKE USAGE ON SCHEMA public FROM \"{{name}}\";",
    "REVOKE CONNECT ON DATABASE ${var.database_name} FROM \"{{name}}\";",
    "DROP ROLE IF EXISTS \"{{name}}\";",
  ]

  rollback_statements = [
    "DROP ROLE IF EXISTS \"{{name}}\";",
  ]
}

resource "vault_policy" "database_readonly" {
  name   = "todolist-database-readonly"
  policy = <<-EOT
    path "${vault_mount.database.path}/creds/${vault_database_secret_backend_role.readonly.name}" {
      capabilities = ["read"]
    }
  EOT
}
