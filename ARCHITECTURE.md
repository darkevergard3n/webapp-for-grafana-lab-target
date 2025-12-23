# 🏗️ Architecture Documentation

## Enterprise Order Management System - Deep Dive

This document provides a comprehensive explanation of the system architecture, design decisions, and how each component contributes to observability.

---

## 📑 Table of Contents

1. [System Overview](#1-system-overview)
2. [Microservices Architecture](#2-microservices-architecture)
3. [Data Flow Patterns](#3-data-flow-patterns)
4. [Observability Architecture](#4-observability-architecture)
5. [Network Architecture](#5-network-architecture)
6. [Security Considerations](#6-security-considerations)
7. [Scaling Patterns](#7-scaling-patterns)
8. [Technology Choices Explained](#8-technology-choices-explained)

---

## 1. System Overview

### 1.1 High-Level Architecture

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              INTERNET / USERS                                │
└─────────────────────────────────────┬───────────────────────────────────────┘
                                      │
                                      ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                           WEBAPP SERVER (VM #1)                              │
│                                                                              │
│  ┌────────────────────────────────────────────────────────────────────────┐ │
│  │                        EDGE LAYER                                      │ │
│  │  ┌──────────────────────────────────────────────────────────────────┐ │ │
│  │  │                     Traefik (API Gateway)                        │ │ │
│  │  │  • SSL/TLS termination (if configured)                           │ │ │
│  │  │  • Path-based routing (/api/orders → order-service)              │ │ │
│  │  │  • Load balancing (round-robin)                                  │ │ │
│  │  │  • Rate limiting                                                 │ │ │
│  │  │  • Metrics exposure (/metrics)                                   │ │ │
│  │  │  Ports: 80 (HTTP), 8080 (Dashboard/Metrics)                      │ │ │
│  │  └──────────────────────────────────────────────────────────────────┘ │ │
│  └────────────────────────────────────────────────────────────────────────┘ │
│                                      │                                       │
│  ┌────────────────────────────────────────────────────────────────────────┐ │
│  │                      APPLICATION LAYER                                 │ │
│  │                                                                        │ │
│  │  ┌─────────────┐ ┌─────────────┐ ┌─────────────┐ ┌─────────────┐     │ │
│  │  │   Order     │ │  Inventory  │ │   Payment   │ │    User     │     │ │
│  │  │   Service   │ │   Service   │ │   Service   │ │   Service   │     │ │
│  │  │             │ │             │ │             │ │             │     │ │
│  │  │  Language:  │ │  Language:  │ │  Language:  │ │  Language:  │     │ │
│  │  │    Go       │ │   Rust 🦀   │ │   Python    │ │    Java     │     │ │
│  │  │             │ │             │ │             │ │             │     │ │
│  │  │ Framework:  │ │ Framework:  │ │ Framework:  │ │ Framework:  │     │ │
│  │  │    Gin      │ │    Axum     │ │   FastAPI   │ │ Spring Boot │     │ │
│  │  │             │ │             │ │             │ │             │     │ │
│  │  │  Port:8001  │ │  Port:8002  │ │  Port:8003  │ │  Port:8004  │     │ │
│  │  └──────┬──────┘ └──────┬──────┘ └──────┬──────┘ └──────┬──────┘     │ │
│  │         │               │               │               │            │ │
│  │  ┌─────────────┐                                                     │ │
│  │  │ Notification│   All services expose:                              │ │
│  │  │   Service   │   • GET  /health  (liveness probe)                  │ │
│  │  │   Node.js   │   • GET  /ready   (readiness probe)                 │ │
│  │  │  Port:8005  │   • GET  /metrics (Prometheus format)               │ │
│  │  └──────┬──────┘   • REST API endpoints                              │ │
│  │         │                                                             │ │
│  └─────────┼────────────────────────────────────────────────────────────┘ │
│            │                                                              │
│  ┌─────────┼────────────────────────────────────────────────────────────┐ │
│  │         ▼              DATA LAYER                                    │ │
│  │  ┌─────────────┐ ┌─────────────┐ ┌─────────────┐                    │ │
│  │  │ PostgreSQL  │ │    Redis    │ │  RabbitMQ   │                    │ │
│  │  │             │ │             │ │             │                    │ │
│  │  │ • Orders    │ │ • Sessions  │ │ • Order     │                    │ │
│  │  │ • Users     │ │ • Cache     │ │   events    │                    │ │
│  │  │ • Inventory │ │ • Rate      │ │ • Notif     │                    │ │
│  │  │ • Payments  │ │   limiting  │ │   queue     │                    │ │
│  │  │             │ │             │ │             │                    │ │
│  │  │ Port: 5432  │ │ Port: 6379  │ │ Port: 5672  │                    │ │
│  │  └──────┬──────┘ └──────┬──────┘ └──────┬──────┘                    │ │
│  │         │               │               │                            │ │
│  │         └───────────────┴───────────────┘                            │ │
│  │                         │                                             │ │
│  │                 Exporters (for Prometheus):                           │ │
│  │                 • postgres_exporter :9187                             │ │
│  │                 • redis_exporter    :9121                             │ │
│  │                 • rabbitmq_exporter :9419                             │ │
│  └─────────────────────────────────────────────────────────────────────┘ │
│                                                                           │
│  ┌─────────────────────────────────────────────────────────────────────┐ │
│  │                     OBSERVABILITY AGENTS                            │ │
│  │                                                                     │ │
│  │  ┌──────────────┐ ┌──────────────┐ ┌──────────────┐               │ │
│  │  │ Node Exporter│ │   cAdvisor   │ │   Promtail   │               │ │
│  │  │              │ │              │ │              │               │ │
│  │  │ • CPU usage  │ │ • Container  │ │ • Collects   │               │ │
│  │  │ • Memory     │ │   CPU/mem    │ │   logs from  │               │ │
│  │  │ • Disk I/O   │ │ • Network    │ │   all        │               │ │
│  │  │ • Network    │ │ • Disk I/O   │ │   containers │               │ │
│  │  │              │ │              │ │              │               │ │
│  │  │ Port: 9100   │ │ Port: 8081   │ │ → Loki       │               │ │
│  │  └──────────────┘ └──────────────┘ └──────────────┘               │ │
│  └─────────────────────────────────────────────────────────────────────┘ │
│                                      │                                    │
└──────────────────────────────────────┼────────────────────────────────────┘
                                       │ Metrics (pull)
                                       │ Logs (push)
                                       │ Traces (push)
                                       ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                          GRAFANA STACK (VM #2)                               │
│                                                                              │
│  ┌───────────────────────────────────────────────────────────────────────┐  │
│  │                         DATA COLLECTION                                │  │
│  │                                                                        │  │
│  │  ┌──────────────┐     ┌──────────────┐     ┌──────────────┐          │  │
│  │  │  Prometheus  │     │     Loki     │     │    Tempo     │          │  │
│  │  │              │     │              │     │              │          │  │
│  │  │ • Scrapes    │     │ • Receives   │     │ • Receives   │          │  │
│  │  │   /metrics   │     │   logs from  │     │   traces     │          │  │
│  │  │   endpoints  │     │   Promtail   │     │   from OTEL  │          │  │
│  │  │ • Stores     │     │ • Indexes    │     │ • Stores     │          │  │
│  │  │   time-series│     │   log data   │     │   spans      │          │  │
│  │  │              │     │              │     │              │          │  │
│  │  │ Port: 9090   │     │ Port: 3100   │     │ Port: 3200   │          │  │
│  │  └──────────────┘     └──────────────┘     └──────────────┘          │  │
│  └───────────────────────────────────────────────────────────────────────┘  │
│                                      │                                       │
│  ┌───────────────────────────────────────────────────────────────────────┐  │
│  │                         VISUALIZATION                                  │  │
│  │                                                                        │  │
│  │  ┌────────────────────────────────────────────────────────────────┐   │  │
│  │  │                        Grafana                                  │   │  │
│  │  │                                                                 │   │  │
│  │  │  • Unified dashboards for metrics, logs, traces                 │   │  │
│  │  │  • Pre-built dashboards for each service                        │   │  │
│  │  │  • Alerting and notification channels                           │   │  │
│  │  │  • Explore mode for ad-hoc queries                              │   │  │
│  │  │                                                                 │   │  │
│  │  │  Port: 3000                                                     │   │  │
│  │  └────────────────────────────────────────────────────────────────┘   │  │
│  │                                                                        │  │
│  │  ┌──────────────┐                                                     │  │
│  │  │ Alertmanager │  Routes alerts to:                                  │  │
│  │  │              │  • Email, Slack, PagerDuty, etc.                    │  │
│  │  │ Port: 9093   │                                                     │  │
│  │  └──────────────┘                                                     │  │
│  └───────────────────────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────────────────────┘
```

### 1.2 Design Principles

| Principle | Implementation |
|-----------|----------------|
| **Separation of Concerns** | Each microservice handles one domain |
| **Loose Coupling** | Services communicate via REST/async messaging |
| **Observable by Default** | Every service exposes `/metrics`, structured logs |
| **Fail Fast** | Health checks, circuit breakers |
| **Infrastructure as Code** | Docker Compose, config files |

---

## 2. Microservices Architecture

### 2.1 Service Responsibilities

#### Order Service (Go)

```
┌─────────────────────────────────────────────────────────────────┐
│                        ORDER SERVICE                             │
│                           (Go/Gin)                               │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  RESPONSIBILITIES:                                               │
│  ├── Create new orders                                           │
│  ├── Update order status (pending → processing → shipped)       │
│  ├── List/search orders with pagination                          │
│  ├── Order workflow orchestration                                │
│  └── Emit order events to message queue                          │
│                                                                  │
│  ENDPOINTS:                                                      │
│  ├── GET    /api/v1/orders          - List all orders           │
│  ├── GET    /api/v1/orders/:id      - Get single order          │
│  ├── POST   /api/v1/orders          - Create order              │
│  ├── PUT    /api/v1/orders/:id      - Update order              │
│  ├── DELETE /api/v1/orders/:id      - Cancel order              │
│  ├── GET    /health                 - Liveness check            │
│  ├── GET    /ready                  - Readiness check           │
│  └── GET    /metrics                - Prometheus metrics        │
│                                                                  │
│  METRICS EXPOSED:                                                │
│  ├── http_requests_total{method, endpoint, status}              │
│  ├── http_request_duration_seconds{method, endpoint}            │
│  ├── orders_created_total                                        │
│  ├── orders_by_status{status}                                    │
│  └── order_processing_duration_seconds                           │
│                                                                  │
│  DEPENDENCIES:                                                   │
│  ├── PostgreSQL (orders table)                                   │
│  ├── Redis (caching)                                             │
│  ├── Inventory Service (stock check)                             │
│  ├── Payment Service (payment processing)                        │
│  └── RabbitMQ (event publishing)                                 │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

#### Inventory Service (Rust 🦀)

```
┌─────────────────────────────────────────────────────────────────┐
│                      INVENTORY SERVICE                           │
│                        (Rust/Axum)                               │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  WHY RUST?                                                       │
│  ├── High-throughput stock operations                            │
│  ├── Concurrent access without data races                        │
│  ├── Memory safety for financial data                            │
│  └── Low latency for real-time inventory checks                  │
│                                                                  │
│  RESPONSIBILITIES:                                               │
│  ├── Track stock levels by SKU and warehouse                     │
│  ├── Reserve stock for pending orders                            │
│  ├── Release stock for cancelled orders                          │
│  ├── Low stock alerts                                            │
│  └── Stock movement history                                      │
│                                                                  │
│  ENDPOINTS:                                                      │
│  ├── GET    /api/v1/inventory             - List all stock      │
│  ├── GET    /api/v1/inventory/:sku        - Get item stock      │
│  ├── POST   /api/v1/inventory/reserve     - Reserve stock       │
│  ├── POST   /api/v1/inventory/release     - Release stock       │
│  ├── POST   /api/v1/inventory/adjust      - Manual adjustment   │
│  ├── GET    /api/v1/inventory/alerts      - Low stock items     │
│  ├── GET    /health                       - Liveness check      │
│  ├── GET    /ready                        - Readiness check     │
│  └── GET    /metrics                      - Prometheus metrics  │
│                                                                  │
│  METRICS EXPOSED:                                                │
│  ├── http_requests_total{method, endpoint, status}              │
│  ├── http_request_duration_seconds{method, endpoint}            │
│  ├── inventory_stock_level{sku, warehouse}                      │
│  ├── inventory_reservations_total                                │
│  ├── inventory_low_stock_items                                   │
│  └── inventory_operations_duration_seconds{operation}            │
│                                                                  │
│  DEPENDENCIES:                                                   │
│  ├── PostgreSQL (inventory table)                                │
│  └── Redis (stock level caching)                                 │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

#### Payment Service (Python)

```
┌─────────────────────────────────────────────────────────────────┐
│                       PAYMENT SERVICE                            │
│                      (Python/FastAPI)                            │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  WHY PYTHON?                                                     │
│  ├── Rich ecosystem for payment integrations                     │
│  ├── Rapid development for business logic                        │
│  ├── Easy async handling with asyncio                            │
│  └── Common choice for fintech backends                          │
│                                                                  │
│  RESPONSIBILITIES:                                               │
│  ├── Process payments (mock gateway)                             │
│  ├── Handle refunds                                              │
│  ├── Payment status tracking                                     │
│  ├── Transaction history                                         │
│  └── Payment method validation                                   │
│                                                                  │
│  ENDPOINTS:                                                      │
│  ├── POST   /api/v1/payments              - Process payment     │
│  ├── GET    /api/v1/payments/:id          - Get payment status  │
│  ├── POST   /api/v1/payments/:id/refund   - Process refund      │
│  ├── GET    /api/v1/payments/order/:id    - Payments by order   │
│  ├── GET    /health                       - Liveness check      │
│  ├── GET    /ready                        - Readiness check     │
│  └── GET    /metrics                      - Prometheus metrics  │
│                                                                  │
│  METRICS EXPOSED:                                                │
│  ├── http_requests_total{method, endpoint, status}              │
│  ├── http_request_duration_seconds{method, endpoint}            │
│  ├── payments_processed_total{status, method}                   │
│  ├── payment_amount_total{currency}                              │
│  ├── refunds_processed_total                                     │
│  └── payment_gateway_latency_seconds                             │
│                                                                  │
│  DEPENDENCIES:                                                   │
│  ├── PostgreSQL (payments table)                                 │
│  └── Redis (idempotency keys)                                    │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

#### User Service (Java)

```
┌─────────────────────────────────────────────────────────────────┐
│                        USER SERVICE                              │
│                     (Java/Spring Boot)                           │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  WHY JAVA/SPRING?                                                │
│  ├── Enterprise standard for auth systems                        │
│  ├── Mature security frameworks (Spring Security)                │
│  ├── Common in banking/enterprise                                │
│  └── Excellent Prometheus integration (Micrometer)               │
│                                                                  │
│  RESPONSIBILITIES:                                               │
│  ├── User registration and authentication                        │
│  ├── JWT token generation and validation                         │
│  ├── Role-based access control (RBAC)                            │
│  ├── User profile management                                     │
│  └── Session management                                          │
│                                                                  │
│  ENDPOINTS:                                                      │
│  ├── POST   /api/v1/users/register        - Register user       │
│  ├── POST   /api/v1/users/login           - Login (get JWT)     │
│  ├── GET    /api/v1/users/me              - Current user        │
│  ├── GET    /api/v1/users/:id             - Get user profile    │
│  ├── PUT    /api/v1/users/:id             - Update profile      │
│  ├── GET    /api/v1/users                 - List users (admin)  │
│  ├── GET    /health                       - Liveness check      │
│  ├── GET    /ready                        - Readiness check     │
│  └── GET    /actuator/prometheus          - Prometheus metrics  │
│                                                                  │
│  METRICS EXPOSED:                                                │
│  ├── http_server_requests_seconds{method, uri, status}          │
│  ├── users_registered_total                                      │
│  ├── login_attempts_total{status}                                │
│  ├── active_sessions_current                                     │
│  └── jwt_tokens_issued_total                                     │
│                                                                  │
│  DEPENDENCIES:                                                   │
│  ├── PostgreSQL (users table)                                    │
│  └── Redis (session store)                                       │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

#### Notification Service (Node.js)

```
┌─────────────────────────────────────────────────────────────────┐
│                    NOTIFICATION SERVICE                          │
│                     (Node.js/Express)                            │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│  WHY NODE.JS?                                                    │
│  ├── Excellent for I/O-bound async operations                    │
│  ├── Great for WebSocket/real-time features                      │
│  ├── NPM ecosystem for email/SMS providers                       │
│  └── Common for notification workers                             │
│                                                                  │
│  RESPONSIBILITIES:                                               │
│  ├── Consume order events from queue                             │
│  ├── Send email notifications (mock)                             │
│  ├── Send SMS notifications (mock)                               │
│  ├── WebSocket for real-time UI updates                          │
│  └── Notification templates                                      │
│                                                                  │
│  ENDPOINTS:                                                      │
│  ├── POST   /api/v1/notifications/send    - Send notification   │
│  ├── GET    /api/v1/notifications         - List sent notifs    │
│  ├── GET    /api/v1/notifications/:id     - Get notification    │
│  ├── WS     /ws                           - WebSocket endpoint  │
│  ├── GET    /health                       - Liveness check      │
│  ├── GET    /ready                        - Readiness check     │
│  └── GET    /metrics                      - Prometheus metrics  │
│                                                                  │
│  METRICS EXPOSED:                                                │
│  ├── http_requests_total{method, endpoint, status}              │
│  ├── http_request_duration_seconds{method, endpoint}            │
│  ├── notifications_sent_total{type, status}                     │
│  ├── notification_queue_size                                     │
│  ├── websocket_connections_current                               │
│  └── email_send_duration_seconds                                 │
│                                                                  │
│  DEPENDENCIES:                                                   │
│  ├── RabbitMQ (message consumer)                                 │
│  └── Redis (rate limiting)                                       │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

### 2.2 Service Communication Patterns

```
┌──────────────────────────────────────────────────────────────────────────────┐
│                        COMMUNICATION PATTERNS                                 │
├──────────────────────────────────────────────────────────────────────────────┤
│                                                                               │
│  1. SYNCHRONOUS (REST API)                                                   │
│     Used for: Request-response patterns, real-time data needs               │
│                                                                               │
│     Frontend ──HTTP──► Order Service                                         │
│     Order Service ──HTTP──► Inventory Service (check stock)                  │
│     Order Service ──HTTP──► Payment Service (process payment)                │
│     Order Service ──HTTP──► User Service (validate user)                     │
│                                                                               │
│  2. ASYNCHRONOUS (Message Queue)                                             │
│     Used for: Event-driven, fire-and-forget, eventual consistency            │
│                                                                               │
│     Order Service ──publish──► RabbitMQ                                      │
│                                    │                                          │
│                                    ├──► Notification Service (order.created) │
│                                    ├──► Inventory Service (order.confirmed)  │
│                                    └──► Analytics Service (future)           │
│                                                                               │
│  3. CACHING PATTERN                                                          │
│     Used for: Reduce database load, improve latency                          │
│                                                                               │
│     Service ──check──► Redis Cache                                           │
│        │                    │                                                 │
│        │               [if miss]                                              │
│        │                    │                                                 │
│        └──────────────► PostgreSQL                                           │
│                             │                                                 │
│                        [populate cache]                                       │
│                             │                                                 │
│                             ▼                                                 │
│                        Redis Cache                                           │
│                                                                               │
└──────────────────────────────────────────────────────────────────────────────┘
```

---

## 3. Data Flow Patterns

### 3.1 Order Creation Flow (Happy Path)

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                        ORDER CREATION FLOW                                  │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│  1. User submits order from Frontend                                        │
│     │                                                                       │
│     ▼                                                                       │
│  2. Request hits Traefik (API Gateway)                                      │
│     │  ├── Logs request                                                     │
│     │  ├── Increments http_requests_total                                   │
│     │  └── Routes to Order Service                                          │
│     │                                                                       │
│     ▼                                                                       │
│  3. Order Service receives request                                          │
│     │  ├── Validates request body                                           │
│     │  ├── Starts transaction timer                                         │
│     │  └── Calls User Service to validate user                              │
│     │                                                                       │
│     ├──────────────────────────────────────────┐                            │
│     │                                          ▼                            │
│     │  4. User Service validates JWT           │                            │
│     │     ├── Returns user data                │                            │
│     │     └── Increments auth_validations      │                            │
│     │◄─────────────────────────────────────────┘                            │
│     │                                                                        │
│     │  5. Order Service calls Inventory Service                              │
│     ├──────────────────────────────────────────┐                            │
│     │                                          ▼                            │
│     │  6. Inventory Service checks stock       │                            │
│     │     ├── Checks Redis cache first         │                            │
│     │     ├── Falls back to PostgreSQL         │                            │
│     │     ├── Reserves stock if available      │                            │
│     │     └── Returns reservation ID           │                            │
│     │◄─────────────────────────────────────────┘                            │
│     │                                                                        │
│     │  7. Order Service calls Payment Service                                │
│     ├──────────────────────────────────────────┐                            │
│     │                                          ▼                            │
│     │  8. Payment Service processes payment    │                            │
│     │     ├── Validates payment method         │                            │
│     │     ├── Calls mock payment gateway       │                            │
│     │     ├── Stores transaction               │                            │
│     │     └── Returns payment confirmation     │                            │
│     │◄─────────────────────────────────────────┘                            │
│     │                                                                        │
│     ▼                                                                        │
│  9. Order Service finalizes order                                            │
│     ├── Saves order to PostgreSQL                                            │
│     ├── Updates order_created_total metric                                   │
│     ├── Records order_processing_duration                                    │
│     └── Publishes event to RabbitMQ                                          │
│                      │                                                       │
│                      ▼                                                       │
│  10. RabbitMQ distributes event                                              │
│      │                                                                       │
│      └──► Notification Service                                               │
│           ├── Consumes order.created event                                   │
│           ├── Sends confirmation email                                       │
│           ├── Updates notifications_sent_total                               │
│           └── Pushes WebSocket update to Frontend                            │
│                                                                              │
│  11. Frontend receives WebSocket update                                      │
│      └── Shows "Order confirmed" toast                                       │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

### 3.2 Metrics Flow

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                           METRICS FLOW                                       │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  WEBAPP SERVER                          GRAFANA STACK VM                     │
│                                                                              │
│  ┌─────────────────────┐                                                    │
│  │   Order Service     │                                                    │
│  │   GET /metrics      │◄────────────┐                                      │
│  │   Port: 8001        │             │                                      │
│  └─────────────────────┘             │                                      │
│                                      │                                      │
│  ┌─────────────────────┐             │       ┌─────────────────────┐       │
│  │  Inventory Service  │             │       │     Prometheus      │       │
│  │   GET /metrics      │◄────────────┤       │                     │       │
│  │   Port: 8002        │             │       │  Scrapes every 15s  │       │
│  └─────────────────────┘             ├───────│  from all targets   │       │
│                                      │       │                     │       │
│  ┌─────────────────────┐             │       │  Stores time-series │       │
│  │  Payment Service    │             │       │  in local storage   │       │
│  │   GET /metrics      │◄────────────┤       │                     │       │
│  │   Port: 8003        │             │       └──────────┬──────────┘       │
│  └─────────────────────┘             │                  │                   │
│                                      │                  │ Query             │
│  ┌─────────────────────┐             │                  ▼                   │
│  │   User Service      │             │       ┌─────────────────────┐       │
│  │ GET /actuator/prom  │◄────────────┤       │      Grafana        │       │
│  │   Port: 8004        │             │       │                     │       │
│  └─────────────────────┘             │       │  Visualizes data    │       │
│                                      │       │  in dashboards      │       │
│  ┌─────────────────────┐             │       │                     │       │
│  │ Notification Service│             │       │  Runs alert rules   │       │
│  │   GET /metrics      │◄────────────┤       │                     │       │
│  │   Port: 8005        │             │       └─────────────────────┘       │
│  └─────────────────────┘             │                                      │
│                                      │                                      │
│  ┌─────────────────────┐             │                                      │
│  │   Node Exporter     │◄────────────┤       SCRAPE TARGETS:               │
│  │   Port: 9100        │             │                                      │
│  └─────────────────────┘             │       - order-service:8001          │
│                                      │       - inventory-service:8002       │
│  ┌─────────────────────┐             │       - payment-service:8003         │
│  │     cAdvisor        │◄────────────┤       - user-service:8004            │
│  │   Port: 8081        │             │       - notification-service:8005    │
│  └─────────────────────┘             │       - node-exporter:9100           │
│                                      │       - cadvisor:8081                │
│  ┌─────────────────────┐             │       - postgres-exporter:9187       │
│  │ postgres_exporter   │◄────────────┤       - redis-exporter:9121          │
│  │   Port: 9187        │             │       - traefik:8080                 │
│  └─────────────────────┘             │                                      │
│                                      │                                      │
│  ┌─────────────────────┐             │                                      │
│  │  redis_exporter     │◄────────────┘                                      │
│  │   Port: 9121        │                                                    │
│  └─────────────────────┘                                                    │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 4. Observability Architecture

### 4.1 Three Pillars of Observability

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                     THREE PILLARS OF OBSERVABILITY                           │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ┌─────────────────────────────────────────────────────────────────────────┐│
│  │                           1. METRICS                                    ││
│  │                         (Prometheus)                                    ││
│  ├─────────────────────────────────────────────────────────────────────────┤│
│  │                                                                         ││
│  │  WHAT: Numerical measurements over time                                 ││
│  │                                                                         ││
│  │  TYPES:                                                                 ││
│  │  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐   ││
│  │  │   Counter   │  │    Gauge    │  │  Histogram  │  │   Summary   │   ││
│  │  │             │  │             │  │             │  │             │   ││
│  │  │ Only goes   │  │ Can go up   │  │ Buckets of  │  │ Percentiles │   ││
│  │  │ up (resets  │  │ or down     │  │ values      │  │ calculated  │   ││
│  │  │ on restart) │  │             │  │             │  │ client-side │   ││
│  │  │             │  │             │  │             │  │             │   ││
│  │  │ Example:    │  │ Example:    │  │ Example:    │  │ Example:    │   ││
│  │  │ requests    │  │ temperature │  │ latency     │  │ latency     │   ││
│  │  │ _total      │  │ CPU usage   │  │ buckets     │  │ quantiles   │   ││
│  │  └─────────────┘  └─────────────┘  └─────────────┘  └─────────────┘   ││
│  │                                                                         ││
│  │  USE CASES:                                                             ││
│  │  • Request rate (requests per second)                                   ││
│  │  • Error rate (% of failed requests)                                    ││
│  │  • Latency distribution (p50, p95, p99)                                 ││
│  │  • Resource utilization (CPU, memory)                                   ││
│  │  • Business metrics (orders per hour)                                   ││
│  │                                                                         ││
│  └─────────────────────────────────────────────────────────────────────────┘│
│                                                                              │
│  ┌─────────────────────────────────────────────────────────────────────────┐│
│  │                            2. LOGS                                      ││
│  │                            (Loki)                                       ││
│  ├─────────────────────────────────────────────────────────────────────────┤│
│  │                                                                         ││
│  │  WHAT: Timestamped, structured text records of events                   ││
│  │                                                                         ││
│  │  FORMAT (Structured JSON):                                              ││
│  │  {                                                                      ││
│  │    "timestamp": "2024-01-15T10:30:00Z",                                ││
│  │    "level": "ERROR",                                                   ││
│  │    "service": "order-service",                                         ││
│  │    "trace_id": "abc123",                                               ││
│  │    "message": "Failed to process payment",                             ││
│  │    "order_id": "ORD-12345",                                            ││
│  │    "error": "Payment gateway timeout"                                  ││
│  │  }                                                                      ││
│  │                                                                         ││
│  │  USE CASES:                                                             ││
│  │  • Debug specific errors                                                ││
│  │  • Audit trail (who did what)                                           ││
│  │  • Root cause analysis                                                  ││
│  │  • Correlate with traces                                                ││
│  │                                                                         ││
│  └─────────────────────────────────────────────────────────────────────────┘│
│                                                                              │
│  ┌─────────────────────────────────────────────────────────────────────────┐│
│  │                           3. TRACES                                     ││
│  │                           (Tempo)                                       ││
│  ├─────────────────────────────────────────────────────────────────────────┤│
│  │                                                                         ││
│  │  WHAT: End-to-end request path across services                          ││
│  │                                                                         ││
│  │  STRUCTURE:                                                             ││
│  │                                                                         ││
│  │  Trace ID: abc123                                                       ││
│  │  ├── Span: Frontend → Traefik (2ms)                                    ││
│  │  │   └── Span: Traefik → Order Service (1ms)                           ││
│  │  │       ├── Span: Order → User Service (5ms)                          ││
│  │  │       ├── Span: Order → Inventory Service (3ms)                     ││
│  │  │       │   └── Span: Inventory → PostgreSQL (2ms)                    ││
│  │  │       └── Span: Order → Payment Service (50ms)                      ││
│  │  │           └── Span: Payment → Gateway (45ms)  ← BOTTLENECK!         ││
│  │  │                                                                      ││
│  │  USE CASES:                                                             ││
│  │  • Find latency bottlenecks                                             ││
│  │  • Understand service dependencies                                      ││
│  │  • Debug distributed failures                                           ││
│  │  • Optimize critical paths                                              ││
│  │                                                                         ││
│  └─────────────────────────────────────────────────────────────────────────┘│
│                                                                              │
│  ┌─────────────────────────────────────────────────────────────────────────┐│
│  │                     CORRELATION (The Magic)                             ││
│  ├─────────────────────────────────────────────────────────────────────────┤│
│  │                                                                         ││
│  │  Metrics → "Error rate spiked at 10:30"                                 ││
│  │              │                                                          ││
│  │              ▼                                                          ││
│  │  Logs    → "Filter by time: 10:30, service: payment-service"            ││
│  │              │                                                          ││
│  │              ▼                                                          ││
│  │  Traces  → "Click trace_id in log → See full request path"              ││
│  │              │                                                          ││
│  │              ▼                                                          ││
│  │  Root Cause: "Payment gateway responded with 503 for 2 minutes"         ││
│  │                                                                         ││
│  └─────────────────────────────────────────────────────────────────────────┘│
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 5. Network Architecture

### 5.1 Docker Network Topology

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                        DOCKER NETWORK TOPOLOGY                               │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ┌─────────────────────────────────────────────────────────────────────────┐│
│  │                        webapp-network (bridge)                          ││
│  │                                                                         ││
│  │    All containers communicate via container names (DNS)                 ││
│  │    Example: order-service can reach http://inventory-service:8002       ││
│  │                                                                         ││
│  │  ┌─────────┐ ┌─────────┐ ┌─────────┐ ┌─────────┐ ┌─────────┐          ││
│  │  │ order   │ │inventory│ │ payment │ │  user   │ │ notif   │          ││
│  │  │ :8001   │ │ :8002   │ │ :8003   │ │ :8004   │ │ :8005   │          ││
│  │  └────┬────┘ └────┬────┘ └────┬────┘ └────┬────┘ └────┬────┘          ││
│  │       │           │           │           │           │                ││
│  │       └───────────┴───────────┴───────────┴───────────┘                ││
│  │                               │                                         ││
│  │  ┌─────────┐ ┌─────────┐ ┌────┴────┐ ┌─────────┐ ┌─────────┐          ││
│  │  │postgres │ │  redis  │ │rabbitmq │ │ traefik │ │frontend │          ││
│  │  │ :5432   │ │ :6379   │ │ :5672   │ │ :80     │ │ :3000   │          ││
│  │  └─────────┘ └─────────┘ └─────────┘ └────┬────┘ └─────────┘          ││
│  │                                           │                            ││
│  └───────────────────────────────────────────┼────────────────────────────┘│
│                                              │                              │
│  EXPOSED PORTS (Host ↔ Container):           │                              │
│  ┌───────────────────────────────────────────┼────────────────────────────┐│
│  │                                           │                            ││
│  │  Host Port    Container         Purpose   │                            ││
│  │  ─────────    ─────────         ───────   │                            ││
│  │  80      →    traefik:80        HTTP      │                            ││
│  │  3000    →    frontend:3000     UI        │                            ││
│  │  8080    →    traefik:8080      Dashboard │                            ││
│  │  5432    →    postgres:5432     DB access │                            ││
│  │  6379    →    redis:6379        Cache     │                            ││
│  │  9100    →    node-exporter     Metrics   ├──► Scraped by Prometheus   ││
│  │  8081    →    cadvisor          Metrics   │    on Grafana VM           ││
│  │  9187    →    postgres-export   Metrics   │                            ││
│  │  9121    →    redis-exporter    Metrics   │                            ││
│  │                                           │                            ││
│  └───────────────────────────────────────────┴────────────────────────────┘│
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

### 5.2 Cross-VM Communication

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                      CROSS-VM COMMUNICATION                                  │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│   WEBAPP VM (192.168.1.10)              GRAFANA VM (192.168.1.20)           │
│                                                                              │
│   ┌─────────────────────┐               ┌─────────────────────┐             │
│   │                     │               │                     │             │
│   │  Services expose    │◄──── PULL ────│    Prometheus       │             │
│   │  /metrics on ports  │  (every 15s)  │    scrape targets:  │             │
│   │                     │               │                     │             │
│   │  • :8001            │               │  - 192.168.1.10:8001│             │
│   │  • :8002            │               │  - 192.168.1.10:8002│             │
│   │  • :8003            │               │  - 192.168.1.10:8003│             │
│   │  • :8004            │               │  - 192.168.1.10:8004│             │
│   │  • :8005            │               │  - 192.168.1.10:8005│             │
│   │  • :9100            │               │  - 192.168.1.10:9100│             │
│   │  • :8081            │               │  - 192.168.1.10:8081│             │
│   │                     │               │                     │             │
│   └─────────────────────┘               └─────────────────────┘             │
│                                                                              │
│   ┌─────────────────────┐               ┌─────────────────────┐             │
│   │                     │               │                     │             │
│   │     Promtail        │──── PUSH ────►│        Loki         │             │
│   │                     │  (HTTP POST)  │      :3100          │             │
│   │  Reads Docker logs  │               │                     │             │
│   │  Ships to Loki      │               │                     │             │
│   │                     │               │                     │             │
│   └─────────────────────┘               └─────────────────────┘             │
│                                                                              │
│   ┌─────────────────────┐               ┌─────────────────────┐             │
│   │                     │               │                     │             │
│   │  OTEL Collector     │──── PUSH ────►│       Tempo         │             │
│   │  (optional)         │   (gRPC)      │      :4317          │             │
│   │                     │               │                     │             │
│   │  Collects traces    │               │                     │             │
│   │  from all services  │               │                     │             │
│   │                     │               │                     │             │
│   └─────────────────────┘               └─────────────────────┘             │
│                                                                              │
│   FIREWALL REQUIREMENTS:                                                     │
│   ─────────────────────                                                     │
│   Webapp VM → Grafana VM:                                                   │
│     • TCP 3100 (Loki - log push)                                            │
│     • TCP 4317 (Tempo - trace push, if using OTEL)                          │
│                                                                              │
│   Grafana VM → Webapp VM:                                                   │
│     • TCP 8001-8005 (service metrics)                                       │
│     • TCP 9100 (node exporter)                                              │
│     • TCP 8081 (cAdvisor)                                                   │
│     • TCP 9187 (postgres exporter)                                          │
│     • TCP 9121 (redis exporter)                                             │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 6. Security Considerations

### 6.1 Production Security Checklist

| Layer | Security Measure | Status in Lab |
|-------|-----------------|---------------|
| Network | Firewall rules between VMs | ⚠️ Configure |
| Network | HTTPS/TLS for all traffic | ⚠️ Optional |
| API | JWT authentication | ✅ Implemented |
| API | Rate limiting | ✅ Via Traefik |
| Database | Non-root users | ✅ Configured |
| Database | Encrypted connections | ⚠️ Optional |
| Secrets | Environment variables | ✅ .env file |
| Secrets | Secret manager integration | ⚠️ Not in lab |
| Containers | Non-root users | ✅ Configured |
| Monitoring | Metrics endpoints protected | ⚠️ Open for lab |

### 6.2 Lab vs Production Differences

```
┌────────────────────┬────────────────────────┬────────────────────────────┐
│ Aspect             │ Lab Setup              │ Production Requirement      │
├────────────────────┼────────────────────────┼────────────────────────────┤
│ Metrics endpoints  │ Open (no auth)         │ Behind auth or VPN         │
│ Database password  │ In .env file           │ In secret manager          │
│ TLS certificates   │ Self-signed or none    │ Proper CA certificates     │
│ API Gateway        │ Basic routing          │ WAF, DDoS protection       │
│ Logging            │ All levels             │ Filtered PII               │
│ Alerting           │ Email/Slack demo       │ PagerDuty, on-call         │
└────────────────────┴────────────────────────┴────────────────────────────┘
```

---

## 7. Scaling Patterns

### 7.1 Horizontal Scaling

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                       HORIZONTAL SCALING PATTERN                             │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  BEFORE (Single Instance):                                                   │
│                                                                              │
│  Traefik ──► order-service (1 instance)                                     │
│                                                                              │
│  AFTER (Scaled):                                                             │
│                                                                              │
│  Traefik ──┬──► order-service-1                                             │
│            ├──► order-service-2                                             │
│            └──► order-service-3                                             │
│                                                                              │
│  SCALING COMMAND:                                                            │
│  docker compose up -d --scale order-service=3                                │
│                                                                              │
│  METRICS IMPACT:                                                             │
│  • Each instance has unique container ID label                               │
│  • sum(rate(requests_total[5m])) aggregates all instances                   │
│  • Can track per-instance performance                                        │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 8. Technology Choices Explained

### 8.1 Why These Languages?

| Language | Service | Reasoning |
|----------|---------|-----------|
| **Go** | Order | Fast compilation, excellent concurrency, small binaries |
| **Rust** | Inventory | Memory safety, zero-cost abstractions, high performance |
| **Python** | Payment | Rapid development, rich ecosystem for integrations |
| **Java** | User | Enterprise standard, mature security frameworks |
| **Node.js** | Notification | Event loop perfect for I/O, great for real-time |
| **TypeScript** | Frontend | Type safety, excellent React ecosystem |

### 8.2 Why These Frameworks?

| Framework | Language | Why Chosen |
|-----------|----------|------------|
| **Gin** | Go | Fastest Go web framework, minimal overhead |
| **Axum** | Rust | Modern, tokio-native, great ergonomics |
| **FastAPI** | Python | Async, auto OpenAPI docs, Pydantic validation |
| **Spring Boot** | Java | Industry standard, comprehensive ecosystem |
| **Express** | Node.js | Simple, widely understood, flexible |
| **Next.js** | TypeScript | SSR/SSG, file-based routing, React ecosystem |

---

## 📚 Further Reading

- [Prometheus Best Practices](https://prometheus.io/docs/practices/)
- [Grafana Loki Documentation](https://grafana.com/docs/loki/latest/)
- [OpenTelemetry Concepts](https://opentelemetry.io/docs/concepts/)
- [12-Factor App Methodology](https://12factor.net/)
- [Microservices Patterns by Chris Richardson](https://microservices.io/patterns/)

---

**Next: [DEPLOYMENT.md](./DEPLOYMENT.md)** - Step-by-step deployment guide
