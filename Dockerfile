FROM dart:stable AS build
WORKDIR /app
COPY lib lib
COPY server server
RUN cd server && dart pub get && dart compile exe bin/server.dart -o /app/run
FROM scratch
COPY --from=build /runtime/ /
COPY --from=build /app/run /app/run
EXPOSE 8080
CMD ["/app/run"]
