FROM openjdk:17-jdk-slim
WORKDIR /app
COPY . .
RUN chmod +x ./gradlew
RUN ./gradlew :backend:installDist
EXPOSE 8080
ENV PORT=8080
CMD ["./backend/build/install/backend/bin/backend"]
