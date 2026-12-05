proxy_connect_timeout 2s;
proxy_read_timeout 15s;
proxy_intercept_errors on;
proxy_set_header Host $host;
proxy_set_header X-Forwarded-For $remote_addr;
add_header Cache-Control no-store;
