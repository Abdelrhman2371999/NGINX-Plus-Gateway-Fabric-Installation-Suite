# NGINX Plus on Ubuntu

For a VM or server without Kubernetes. Based on the [official guide](https://docs.nginx.com/nginx/admin-guide/installing-nginx/installing-nginx-plus/).

You need three files from MyF5: `nginx-repo.crt`, `nginx-repo.key` and `license.jwt`. Since R33, NGINX Plus does not start without the JWT.

```bash
# Repository credentials
sudo mkdir -p /etc/ssl/nginx
sudo install -m 644 nginx-repo.crt /etc/ssl/nginx/
sudo install -m 600 nginx-repo.key /etc/ssl/nginx/

# License, in place before the package starts NGINX
sudo mkdir -p /etc/nginx
sudo install -m 644 license.jwt /etc/nginx/license.jwt

# Repository
sudo apt update
sudo apt install -y apt-transport-https lsb-release ca-certificates wget gnupg2 ubuntu-keyring
wget -qO - https://cs.nginx.com/static/keys/nginx_signing.key | gpg --dearmor |
  sudo tee /usr/share/keyrings/nginx-archive-keyring.gpg >/dev/null
echo "deb [signed-by=/usr/share/keyrings/nginx-archive-keyring.gpg] https://pkgs.nginx.com/plus/ubuntu $(lsb_release -cs) nginx-plus" |
  sudo tee /etc/apt/sources.list.d/nginx-plus.list
sudo wget -P /etc/apt/apt.conf.d https://cs.nginx.com/static/files/90pkgs-nginx

# Install
sudo apt update
sudo apt install -y nginx-plus
nginx -v
sudo systemctl enable --now nginx
```

The server must also be able to send usage reports. See [subscription licenses](https://docs.nginx.com/solutions/about-subscription-licenses/).

## Dashboard

Keep the API read-only and local, and reach it over an SSH tunnel. A writable API on an open port lets anyone change your upstreams.

```nginx
# /etc/nginx/conf.d/dashboard.conf
server {
    listen 127.0.0.1:8080;
    root /usr/share/nginx/html;

    location /api/ {
        api write=off;
    }
    location = /dashboard.html {}
}
```

```bash
sudo nginx -t && sudo systemctl reload nginx
ssh -L 8080:127.0.0.1:8080 user@server    # then open http://localhost:8080/dashboard.html
```

## Common problems

| Symptom | Fix |
|---|---|
| `apt update` returns 400 or 403 | Certificate or key is wrong or expired: `openssl x509 -noout -dates -in /etc/ssl/nginx/nginx-repo.crt` |
| APT ignores the certificate | `90pkgs-nginx` belongs in `/etc/apt/apt.conf.d/`, not `sources.list.d/` |
| "Release file not found" | Your Ubuntu release is not supported by the current NGINX Plus version |
| NGINX fails to start and mentions the license | `/etc/nginx/license.jwt` is missing, empty or expired |
| Open source NGINX is already installed | Back up `/etc/nginx`, remove the `nginx` packages, then install `nginx-plus` |
