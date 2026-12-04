# One container for the public demo (D-68): the Spring Boot API also serves the Flutter web app,
# so there is a single address, no CORS, and it fits a free hosting plan. Official images only.

# 1. Flutter web app, built from the official Flutter repository at the version the project uses.
FROM debian:bookworm-slim AS web
RUN apt-get update \
 && apt-get install -y --no-install-recommends git curl unzip xz-utils ca-certificates \
 && rm -rf /var/lib/apt/lists/*
ARG FLUTTER_VERSION=3.50.1
RUN git clone --depth 1 --branch ${FLUTTER_VERSION} https://github.com/flutter/flutter.git /opt/flutter
ENV PATH=/opt/flutter/bin:$PATH
# Render's builder can't change file owners; without this, Flutter's tar extraction fails there.
ENV TAR_OPTIONS=--no-same-owner
RUN flutter config --no-analytics --no-cli-animations && flutter precache --web
WORKDIR /src/mobile
COPY mobile/pubspec.yaml mobile/pubspec.lock ./
RUN flutter pub get
COPY mobile/ ./
RUN flutter build web --release --dart-define=API_BASE_URL=same-origin --dart-define=DEMO=true

# 2. The API.
FROM eclipse-temurin:21-jdk AS api
WORKDIR /src/backend
COPY backend/ ./
RUN sed -i 's/\r$//' gradlew && chmod +x gradlew && ./gradlew --no-daemon -q bootJar -x test \
 && cp build/libs/*-SNAPSHOT.jar /app.jar

# 3. Runtime: small JRE, non-root user, sized for a 512 MB free instance.
FROM eclipse-temurin:21-jre
RUN useradd --system --no-create-home app
WORKDIR /app
COPY --from=api /app.jar app.jar
COPY --from=web /src/mobile/build/web ./web
ENV SPRING_WEB_RESOURCES_STATIC_LOCATIONS=file:/app/web/
USER app
EXPOSE 8080
ENTRYPOINT ["java", "-Xmx256m", "-XX:MaxMetaspaceSize=160m", "-XX:ReservedCodeCacheSize=48m", "-Xss512k", \
            "-XX:+UseSerialGC", "-XX:TieredStopAtLevel=1", "-jar", "/app/app.jar"]
