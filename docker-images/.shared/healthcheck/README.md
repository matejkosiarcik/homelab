# Healthcheck probes

The `healthcheck` binary accepts one or more `--endpoint` JSON or YAML objects. Run `healthcheck --help` for all supported fields and the network host restrictions. Database and S3 checks use the same timeout and network restrictions as other probes.

Examples (single quotes let the healthcheck expand placeholders after parsing the endpoint):

```sh
healthcheck --endpoint '{url: "postgres://postgres:5432/database", username: "${POSTGRES_USER}", password: "${POSTGRES_PASSWORD}", tls: true, tlsServerCACert: "/homelab/certs/postgres.crt"}'
healthcheck --endpoint '{url: "redis://redis:6379/0", password: "${REDIS_PASSWORD}"}'
healthcheck --endpoint '{url: "mysql://mysql:3306/database", username: "${MYSQL_USER}", password: "${MYSQL_PASSWORD}", tls: true, tlsServerCACert: "/homelab/certs/mysql-ca.pem"}'
healthcheck --endpoint '{url: "s3://minio:9000/my-bucket", username: "${MINIO_ROOT_USER}", password: "${MINIO_ROOT_PASSWORD}"}'
healthcheck --endpoint '{url: "mongodb://mongodb:27017/unifi", username: "${MONGO_INITDB_ROOT_USERNAME}", password: "${MONGO_INITDB_ROOT_PASSWORD}", mongoAuthSource: "admin"}'
healthcheck --endpoint '{url: "sqlite:///data/database.sqlite"}'
healthcheck --endpoint '{url: "http://localhost:9090", basicAuthUsername: "${HTTP_USER}", basicAuthPassword: "${HTTP_PASSWORD}"}'
```

- `postgres` and `postgresql` connect to the named database and ping it. They support PostgreSQL password authentication, including SCRAM. The default port is 5432.
- `redis` and `rediss` authenticate, select the optional numeric database (default 0), and send `PING`. `rediss` enables TLS. The default port is 6379.
- `mysql` and `mariadb` connect to the optional named database and ping it. The default port is 3306.
- `mongodb` authenticates and pings a single MongoDB server (version 4.4 or newer). The default port is 27017. `mongoAuthSource` selects the authentication database; if omitted, it defaults to the URL database or `admin` if no database was specified. The driver negotiates SCRAM by default; `mongoAuthMechanism` can explicitly select `SCRAM-SHA-1`, `SCRAM-SHA-256`, or `MONGODB-X509`. X.509 authentication requires TLS and a client certificate, and defaults the authentication source to `$external`.
- `s3` performs a path-style `HeadBucket` request against the named bucket. The credentials need permission to access that bucket. Omit credentials for anonymous access. `s3Region` sets the signing region (default `us-east-1`) and `s3SessionToken` provides an optional session token. The default port is 80, or 443 with TLS.
- `sqlite` opens an existing absolute path read-only and runs `PRAGMA quick_check(1)`. It does not create missing databases.

For network probes, set `username` and `password` to literal values or environment variable placeholders. Alternatively, percent-encoded credentials can be supplied in URL user info; do not combine URL user info with credential fields. For Redis password-only authentication, leave the username empty. For S3, the username and password are the access key and secret key.

Set `tls: true` to enable TLS for PostgreSQL, Redis, MySQL/MariaDB, MongoDB, or S3. Setting `insecure`, `tlsServerCACert`, `tlsClientCert`, or `tlsClientKey` also enables TLS. `tlsServerCACert` adds a PEM CA to the system trust store; `tlsClientCert` and `tlsClientKey` provide a client certificate and must be used together. `insecure: true` disables server certificate verification. TLS connections do not fall back to plaintext. URL queries are rejected for these probes; use the endpoint fields instead.

Database and S3 probe URLs expand `${NAME}` and `${NAME:-default}` from the environment. The same expansion is available in `username`, `password`, `mongoAuthSource`, `mongoAuthMechanism`, `s3Region`, `s3SessionToken`, `timeout`, `tlsServerCACert`, `tlsClientCert`, and `tlsClientKey`. A missing variable without a default is an error; `:-` also uses the default when the variable is empty. Expansion happens once, without recursively expanding the value. Boolean fields such as `tls` and `insecure` remain JSON or YAML booleans. HTTP probes also expand `basicAuthUsername` and `basicAuthPassword`.

For example, single quotes protect the placeholders from the invoking shell so the healthcheck performs the expansion:

```sh
healthcheck --endpoint '{url: "postgres://${DB_HOST:-postgres}:${DB_PORT:-5432}/${DB_NAME}", username: "${DB_USER}", password: "${DB_PASSWORD}", tlsServerCACert: "${DB_CA_CERT}"}'
```

URL expansion inserts the value literally; it does not percent-encode URL components. Use the `username` or `password` fields for credentials with URL-reserved characters. Values substituted into credential fields are used literally, including quotes and other special characters.
