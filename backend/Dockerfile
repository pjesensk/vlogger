# VLogger Backend — Multi-stage Dockerfile
# Implements: NFR-10 (deployable via Podman containers)
# Runtime: JDK 25 (Eclipse Temurin)

# Stage 1: Build
FROM eclipse-temurin:25-jdk AS builder
WORKDIR /app

COPY build.gradle.kts settings.gradle.kts gradle.properties ./
COPY gradle/ gradle/
COPY gradlew ./
RUN chmod +x gradlew && ./gradlew dependencies --no-daemon || true

COPY src/ src/
COPY config/ config/
RUN ./gradlew bootJar --no-daemon -x test -x checkstyleMain -x spotbugsMain

# Stage 2: Runtime
FROM eclipse-temurin:25-jre
WORKDIR /app

COPY --from=builder /app/build/libs/*.jar app.jar

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=3s --retries=3 \
  CMD curl -f http://localhost:8080/actuator/health || exit 1

ENTRYPOINT ["java", \
  "--enable-native-access=ALL-UNNAMED", \
  "-jar", "app.jar"]
