FROM swift:6.4.4-noble AS builder

WORKDIR /app
COPY Package.swift Package.resolved ./
RUN swift package resolve --force-resolved-versions
COPY Sources/ ./Sources/
COPY Tests/ ./Tests/
RUN swift build -c release --static-swift-stdlib --product Server \
    && strip .build/release/Server \
    && cp .build/release/Server /app/reversiswift

FROM gcr.io/distroless/cc-debian13:nonroot

WORKDIR /app
COPY --from=builder --chown=nonroot:nonroot /app/reversiswift ./reversiswift
COPY --chown=nonroot:nonroot public/ ./public/
ENV PORT=8080
EXPOSE 8080
CMD ["/app/reversiswift"]
