FROM nginx:alpine

RUN rm /etc/nginx/conf.d/default.conf

COPY nginx.conf /etc/nginx/conf.d/courier.conf

# The /courier prefix comes from where the bundle lands in the image, not from an
# nginx alias — same arrangement as pos-web. It must match --base-href.
COPY web/ /usr/share/nginx/html/courier/

EXPOSE 80
