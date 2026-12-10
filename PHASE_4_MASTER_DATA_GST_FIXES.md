# Phase 4 – Product, Category, Customer & GST Fixes Report

**Date:** 2026-12-10  
**Status:** COMPLETED (Backend Tenant Isolation + HSN Lookup + Role Enforcement)

## Implemented Fixes
1. **Products (`ProductService.cs`, `ProductsController.cs`)**:
   - Added `[Authorize(Roles = RoleConstants.Admin)]` to `PATCH /api/v1/products/{id}/availability`.
   - Enforced `CompanyId` ownership on `UpdateProductAvailabilityAsync`, `UpdateProductStatusAsync`, `UpdateProductImageAsync`, `SearchProductsAsync`, and `GetCategoriesDropdownAsync`.
2. **Categories (`CategoryService.cs`)**:
   - Injected `ICurrentUserService` and enforced `CompanyId` filtering on all category reads, duplicate checks, creates, updates, status changes, sort order updates, and deletes.
   - Scoped memory cache keys by `companyId` (`categories_{companyId}_{status}`).
3. **Customers (`CustomerService.cs`)**:
   - Enforced `CompanyId` filtering across `GetCustomersAsync`, `GetCustomerByIdAsync`, `LookupCustomersAsync`, `CreateCustomerAsync`, `UpdateCustomerAsync`, and `GetCustomerPurchaseHistoryAsync` (plus `ShopId` for Cashiers).
4. **GST & Tax (`GstService.cs`)**:
   - Removed hardcoded `CompanyId = 1` and global cache keys; scoped all `Tax`, `HsnSac`, `GstConfiguration`, `CreditNote`, and `GetGstSummaryAsync` queries by `CompanyId`.
   - Replaced hardcoded `"2106"` HSN in `GetGstSummaryAsync` with actual `Product.HSNCode` lookup.

## Verification
- `Phase1TenantIsolationTests` (4 tests), `GstServiceTests`, and `CustomerServiceTests` all pass.
