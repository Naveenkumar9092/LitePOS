# Phase 8 – Database & Migrations Report

**Date:** 2026-12-10  
**Status:** ANALYZED & DOCUMENTED (No Destructive Schema Changes Executed Without Live DB Target)

## Current State & Required Schema Upgrades
1. **EF Core Snapshot Drift**: `BillingPOSDbContextModelSnapshot.cs` tracks 18 of 31 entities. The remaining 13 entities (`PosApplication`, `PlatformAuditLog`, `CashRegister`, `Refund`, `Tax`, `HsnSac`, `GstConfiguration`, `CreditNote`, `CreditNoteItem`, `SyncAuditLog`, `PrinterConfiguration`, `NotificationAuditLog`, `ShopPreference`) require a unified EF Core migration.
2. **Foreign Keys & Tenant Columns**:
   - Add `Order.CashierId` (`long?` FK -> `User.Id`), `OrderDetail.ProductId` FK, `InvoiceItem.ProductId` FK, `Product.TaxId` FK, `CashRegister.ShopId` & `CashRegister.CashierId` FKs, `Refund.PaymentId` FK, `Device.CompanyId`/`ShopId` FKs, `ShopPreference` FKs, and `PlatformAuditLog` FKs.
3. **Tenant-Scoped Composite Unique Indexes**:
   - Replace global unique indexes on `Order.OrderNumber`, `Invoice.InvoiceNumber`, and `CreditNote.CreditNoteNumber` with composite `(CompanyId, ShopId, Number)` unique indexes.
   - Add indexes on `CompanyId`, `ShopId`, `Invoices.InvoiceDateUtc`, `Orders.OrderStatus`, and `CashRegisters.IsOpen`.
4. **PostgreSQL Identity Sequence**:
   - After `DatabaseSeeder.EnsureHierarchySchemaAsync` inserts `Applications.Id = 1`, synchronize the sequence with `SELECT setval(pg_get_serial_sequence('"Applications"', 'Id'), COALESCE(MAX("Id"), 1)) FROM "Applications";`.
