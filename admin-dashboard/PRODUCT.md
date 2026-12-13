# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Users

The primary user is a LocCoc Super Admin operating the platform from a desktop. This dashboard is for platform operations, not for end users.

## Product Purpose

LocCoc Admin helps administrators monitor and operate LocCoc, a moments-sharing platform with Moments, Friends, Live Widgets, paid Gold/Plus tiers, and PayOS payments.

Success means an administrator can quickly see user and revenue metrics, active subscribers, and failed transactions; find a user or transaction in a few actions; manage users and tiers; inspect audit logs; and monitor service status.

## Operating Context

The dashboard is a Vietnamese-language web application for desktop operations. It includes overview, user, tier, PayOS transaction, audit log, and infrastructure/service areas. It has Demo Data and Live Gateway modes.

## Capabilities and Constraints

- The existing dashboard models platform metrics, users, Friends/Moments/Widgets counts, subscription tiers, PayOS transactions, audit logs, and service health.
- Demo Data uses local mock data. Live Gateway requests some data from the Gateway; other data remains mocked, and failed requests can fall back to mock data. Do not present every dashboard value as live.
- Preserve existing APIs, routes, data, payment logic, and the Demo Data / Live Gateway modes. Only represent data and behavior supported by the code.
- The product is not a rental or boarding-house management system. Do not add rental-management concepts, features, or claims.
- Keep authorization and permissions aligned with existing code; do not introduce roles or permissions.

## Brand Commitments

Use the LocCoc name and preserve the existing logo. Use concise, clear Vietnamese and VND. The user prefers a bright, simple interface; no detailed visual system is specified here.

## Evidence on Hand

- Dashboard entry and workflows: [src/app/page.tsx](./src/app/page.tsx)
- API and Demo Data behavior: [src/lib/api-client.ts](./src/lib/api-client.ts), [src/lib/mock-data.ts](./src/lib/mock-data.ts)
- Existing brand asset: [public/loccoc-logo.jpg](./public/loccoc-logo.jpg)

## Accessibility & Inclusion

Target WCAG 2.1 AA. Ensure sufficient text contrast, keyboard operability, and status indicators that do not rely on color alone.
