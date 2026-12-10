FROM debian:bookworm

RUN apt-get update && \
	apt-get install -y --no-install-recommends \
	nginx \
	openssl && \
	rm -rf /var/lib/apt/lists/*

RUN	rm -f /etc/nginx/sites-enabled/default

COPY	conf/default.conf /etc/nginx/sites-enabled/inception.conf

EXPOSE	443

CMD	["nginx", "-g", "daemon off;"]