FROM dart:stable AS build
WORKDIR /app
COPY pubspec.* ./
RUN dart pub get
COPY . .
RUN dart compile exe bin/server.dart -o /app/relay

FROM scratch
COPY --from=build /runtime/ /
COPY --from=build /app/relay /app/relay
COPY --from=build /app/web /app/web
ENV PRIVACY_FILE=/app/web/privacy.html
ENV CONSOLE_DIR=/app/web/console
# Mount a volume here so pairings survive restarts.
ENV DATA_FILE=/data/relay-data.json
ENV PHOTO_DIR=/data/photos
EXPOSE 8080
ENTRYPOINT ["/app/relay"]
