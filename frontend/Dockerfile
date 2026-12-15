FROM debian:bookworm-slim AS build
ARG FLUTTER_VERSION=3.50.1
# Empty = same-origin relative URLs (nginx proxies /api to the backend), so
# the web app works from phones/other LAN devices, not only localhost.
ARG API_BASE_URL=

# Install the exact Flutter SDK (Dart 3.14) this project requires.
# ghcr.io/cirruslabs/flutter:stable currently ships Dart 3.12, which
# cannot satisfy pubspec.yaml's sdk: ^3.14.0 constraint.
RUN apt-get update \
 && apt-get install -y --no-install-recommends git curl ca-certificates unzip xz-utils zip \
 && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --branch ${FLUTTER_VERSION} https://github.com/flutter/flutter.git /opt/flutter
ENV PATH="/opt/flutter/bin:$PATH"
RUN flutter config --no-analytics && flutter --version && flutter precache --web

WORKDIR /app
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get
COPY . .
RUN flutter build web --release --dart-define=API_BASE_URL=$API_BASE_URL

FROM nginx:alpine
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/build/web /usr/share/nginx/html
EXPOSE 80
CMD ["nginx", "-g", "daemon off;"]
