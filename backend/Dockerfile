# syntax=docker/dockerfile:1
FROM golang:1.27-alpine AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 go build -trimpath -ldflags "-s -w" -o /out/serverhelm-server ./cmd/server

FROM alpine:3.22
RUN apk add --no-cache ca-certificates tzdata \
	&& adduser -D -H -u 10001 serverhelm
COPY --from=build /out/serverhelm-server /usr/local/bin/serverhelm-server
USER serverhelm
EXPOSE 8080
ENTRYPOINT ["serverhelm-server"]
CMD ["serve"]
