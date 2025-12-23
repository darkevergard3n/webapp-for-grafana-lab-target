// =============================================================================
// GO MODULE FILE
// =============================================================================
// This file defines the Go module and its dependencies.
// Go modules are Go's dependency management system (introduced in Go 1.11).
//
// COMMANDS:
// - go mod init <name>    : Initialize a new module
// - go mod tidy           : Add missing and remove unused dependencies
// - go get <package>      : Add a dependency
// - go mod download       : Download all dependencies
// =============================================================================

module order-service

// Go version required
go 1.21

// Dependencies
require (
	// Gin - Web framework
	// Fast, minimalist HTTP framework inspired by Sinatra
	github.com/gin-gonic/gin v1.9.1

	// PostgreSQL driver
	// Pure Go driver for database/sql
	github.com/lib/pq v1.10.9

	// Redis client
	// Type-safe Redis client for Go
	github.com/go-redis/redis/v8 v8.11.5

	// RabbitMQ client
	// AMQP 0.9.1 client for Go
	github.com/rabbitmq/amqp091-go v1.9.0

	// Prometheus client
	// Official Prometheus instrumentation library
	github.com/prometheus/client_golang v1.18.0

	// UUID library
	// For generating unique identifiers
	github.com/google/uuid v1.5.0
)
