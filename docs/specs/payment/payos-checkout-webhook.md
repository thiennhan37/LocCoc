# Technical Specification: PayOS Checkout & Webhook Handling

## 1. Overview
Đặc tả kỹ thuật luồng khởi tạo thanh toán qua VietQR và xử lý Webhook từ PayOS trong module `payment-service` của hệ thống LocCoc.

## 2. Architecture & Data Flow

```mermaid
sequenceDiagram
    autonumber
    actor User as Client / Flutter App
    participant GW as API Gateway (:8080)
    participant PS as Payment Service (:8085)
    participant DB as MySQL (payment_db)
    participant Redis as Redis (:6379)
    participant PayOS as PayOS API / Gateway
    participant Kafka as Kafka (payment.events)

    User->>GW: POST /payments/checkout {userId, tierCode, billingCycle}
    GW->>PS: Proxy POST /payments/checkout
    PS->>DB: Check & validate Tier
    PS->>PayOS: Create Payment Link (v2 CreatePaymentLinkRequest)
    PayOS-->>PS: Return checkoutUrl & qrCode
    PS->>DB: Save PaymentTransaction (status=PENDING)
    PS-->>GW: Return ApiResponse<CheckoutResponse>
    GW-->>User: Return QR Code / Checkout URL

    Note over User,PayOS: User scans VietQR & transfers money
    PayOS->>GW: POST /payments/webhook/payos (with HMAC signature)
    GW->>PS: Proxy POST /payments/webhook/payos
    PS->>PS: Verify HMAC SHA256 signature
    PS->>Redis: Acquire lock:order:<orderCode>
    PS->>DB: Find transaction & check Idempotency
    alt Transaction is PENDING
        PS->>DB: Update status = PAID
        PS->>DB: Activate / Extend User Subscription
        PS->>Kafka: Publish PAYMENT_SUCCESS & SUBSCRIPTION_UPGRADED
    end
    PS->>Redis: Release lock
    PS-->>GW: HTTP 200 { success: true, message: "Webhook processed" }
    GW-->>PayOS: HTTP 200 OK
```

## 3. Endpoints

### 3.1. Khởi tạo thanh toán
- **URL**: `POST /payments/checkout`
- **Request Body**:
  ```json
  {
    "userId": "usr_test123",
    "tierCode": "PRO",
    "billingCycle": "MONTHLY",
    "returnUrl": "http://localhost:8080/payments/success",
    "cancelUrl": "http://localhost:8080/payments/cancel"
  }
  ```
- **Response**:
  ```json
  {
    "success": true,
    "statusCode": 200,
    "message": "Checkout initiated successfully",
    "data": {
      "orderCode": 1740000000000,
      "checkoutUrl": "https://pay.payos.vn/web/...",
      "qrCode": "vietqr://...",
      "amount": 99000,
      "status": "PENDING",
      "expiresAt": "2026-12-26T04:15:00Z"
    }
  }
  ```

### 3.2. Webhook Callback
- **URL**: `POST /payments/webhook/payos`
- **Headers**: PayOS Standard Headers
- **Payload**: Standard PayOS Webhook Data (`code`, `desc`, `data: { orderCode, amount, reference, transactionDateTime, ... }`, `signature`).
- **Response**: Luôn trả về `HTTP 200 OK` (`{"success": true, "message": "Webhook processed"}`).

## 4. Security & Error Handling
- **Signature Verification**: Bắt buộc mọi webhook body đều phải được xác thực bằng `payOS.webhooks().verify(body)` sử dụng `PAYOS_CHECKSUM_KEY`.
- **Idempotency**: Dùng Redis Key `lock:order:{orderCode}` với TTL 10 giây để chống duplicate execution.
- **PayOS Verification Ping**: Khi đăng ký webhook, PayOS gửi 1 request test, controller nhận diện và trả về HTTP 200 ngay lập tức.

## 5. Manual payment status verification
- The authenticated client can request `GET /payments/{orderCode}?verifyProvider=true` for a pending order it owns.
- Payment Service queries the PayOS payment link and reconciles only a `PAID` link whose order code, total amount, and amount paid exactly match the locally recorded transaction.
- Reconciliation reuses the same locked, idempotent payment handler as the signed webhook. Client return URLs and QR scans never mark a payment successful by themselves.
- Normal polling reads local status only; manual refresh and the payment-result screen request provider verification. Webhooks remain the primary update path.

## 6. Explicit checkout cancellation
- The authenticated client can call `POST /payments/{orderCode}/cancel` only for its own order.
- Payment Service reads the current PayOS link before cancellation and requests cancellation only while PayOS reports `PENDING`.
- PayOS `PAID` is reconciled as a successful payment; an in-progress provider state is not reported as cancelled. The local transaction becomes `CANCELLED` only after PayOS confirms cancellation.
- If cancellation is ambiguous or the provider call fails, the service reads PayOS again to resolve a possible payment/cancellation race. A verified late SUCCESS webhook remains authoritative.
- The app asks for confirmation before cancelling. The checkout back arrow remains navigation only; leaving the screen does not cancel the provider link.

## 7. Checkout expiry
- Checkout links expire 15 minutes after creation by default (`PAYMENT_CHECKOUT_EXPIRATION_MINUTES`); the same expiry instant is sent to PayOS and persisted as `payment_transactions.expires_at`.
- `CheckoutResponse.expiresAt` is the authoritative UTC expiry timestamp used by the app countdown. The app does not decide payment success/failure locally.
- A scheduled Payment Service job marks expired PENDING orders FAILED (default scan interval: 10 seconds). A status check at/after expiry first reconciles against PayOS; an unpaid order is then marked FAILED.
- A verified PayOS SUCCESS received after local timeout still grants the purchased subscription, preventing a delayed notification from losing a real payment.
- Fresh MySQL initialization seeds PRO at 49,000 VND and VIP at 89,000 VND in both `payment_db` and `admin_db`. The SQL upsert does not rerun automatically for an existing Docker volume; apply it explicitly or publish the current Admin tier catalog to synchronize existing databases.
