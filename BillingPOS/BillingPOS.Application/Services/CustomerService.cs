using BillingPOS.Application.DTOs;
using BillingPOS.Application.Interfaces;
using BillingPOS.Domain.Entities;
using BillingPOS.Domain.Enums;
using BillingPOS.Domain.Interfaces;
using FluentValidation;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;

namespace BillingPOS.Application.Services;

public class CustomerService : ICustomerService
{
    private readonly IRepository<Customer> _customerRepository;
    private readonly IRepository<Invoice> _invoiceRepository;
    private readonly IUnitOfWork _unitOfWork;
    private readonly IDateTimeService _dateTimeService;
    private readonly ICurrentUserService _currentUserService;
    private readonly IValidator<CreateCustomerDto> _createCustomerValidator;
    private readonly IValidator<UpdateCustomerDto> _updateCustomerValidator;
    private readonly ILogger<CustomerService> _logger;

    public CustomerService(
        IRepository<Customer> customerRepository,
        IRepository<Invoice> invoiceRepository,
        IUnitOfWork unitOfWork,
        IDateTimeService dateTimeService,
        ICurrentUserService currentUserService,
        IValidator<CreateCustomerDto> createCustomerValidator,
        IValidator<UpdateCustomerDto> updateCustomerValidator,
        ILogger<CustomerService> logger)
    {
        _customerRepository = customerRepository;
        _invoiceRepository = invoiceRepository;
        _unitOfWork = unitOfWork;
        _dateTimeService = dateTimeService;
        _currentUserService = currentUserService;
        _createCustomerValidator = createCustomerValidator;
        _updateCustomerValidator = updateCustomerValidator;
        _logger = logger;
    }

    private bool IsSAdmin => string.Equals(_currentUserService.Role, "SAdmin", StringComparison.OrdinalIgnoreCase);

    private long RequireCompanyId()
    {
        if (!_currentUserService.IsAuthenticated)
        {
            return _currentUserService.CompanyId ?? 1;
        }
        var companyId = _currentUserService.CompanyId ?? 0;
        if (companyId <= 0)
        {
            throw new UnauthorizedAccessException("Authenticated company context is required.");
        }
        return companyId;
    }

    public async Task<PagedCustomersResultDto> GetCustomersAsync(CustomerFilterDto filter, CancellationToken cancellationToken = default)
    {
        var query = _customerRepository.Query()
            .Include(c => c.Invoices.Where(i => i.InvoiceStatus != InvoiceStatus.Cancelled))
            .AsNoTracking();

        if (!IsSAdmin)
        {
            var companyId = RequireCompanyId();
            query = query.Where(c => c.CompanyId == companyId);
        }

        if (!string.IsNullOrWhiteSpace(filter.Search))
        {
            var s = filter.Search.Trim().ToLower();
            query = query.Where(c => c.CustomerName.ToLower().Contains(s) || c.MobileNumber.Contains(s));
        }

        var totalCount = await query.CountAsync(cancellationToken);
        var page = filter.PageNumber < 1 ? 1 : filter.PageNumber;
        var size = filter.PageSize < 1 ? 20 : filter.PageSize;

        var items = await query
            .OrderByDescending(c => c.CreatedAtUtc)
            .Skip((page - 1) * size)
            .Take(size)
            .ToListAsync(cancellationToken);

        var dtoList = items.Select(c =>
        {
            var activeInvoices = c.Invoices.ToList();
            var totalCountInv = activeInvoices.Count;
            var totalSpent = activeInvoices.Sum(i => i.GrandTotal);
            var lastVisit = activeInvoices.OrderByDescending(i => i.InvoiceDateUtc).FirstOrDefault()?.InvoiceDateUtc;

            return new CustomerDto(
                c.Id,
                c.CustomerGuid,
                c.CustomerName,
                c.MobileNumber,
                c.WhatsAppNumber,
                c.Email,
                c.Address,
                c.GSTIN,
                c.EmailConsent,
                c.WhatsAppConsent,
                totalCountInv,
                totalSpent,
                lastVisit,
                c.IsActive,
                c.CreatedAtUtc
            );
        }).ToList();

        var totalPages = (int)Math.Ceiling(totalCount / (double)size);

        return new PagedCustomersResultDto(dtoList, totalCount, page, size, totalPages);
    }

    public async Task<CustomerDto> GetCustomerByIdAsync(long id, CancellationToken cancellationToken = default)
    {
        var query = _customerRepository.Query()
            .Include(c => c.Invoices.Where(i => i.InvoiceStatus != InvoiceStatus.Cancelled))
            .Where(c => c.Id == id);

        if (!IsSAdmin)
        {
            var companyId = RequireCompanyId();
            query = query.Where(c => c.CompanyId == companyId);
        }

        var customer = await query.FirstOrDefaultAsync(cancellationToken);

        if (customer == null)
        {
            throw new KeyNotFoundException($"Customer with ID {id} was not found.");
        }

        var activeInvoices = customer.Invoices.ToList();
        var totalCountInv = activeInvoices.Count;
        var totalSpent = activeInvoices.Sum(i => i.GrandTotal);
        var lastVisit = activeInvoices.OrderByDescending(i => i.InvoiceDateUtc).FirstOrDefault()?.InvoiceDateUtc;

        return new CustomerDto(
            customer.Id,
            customer.CustomerGuid,
            customer.CustomerName,
            customer.MobileNumber,
            customer.WhatsAppNumber,
            customer.Email,
            customer.Address,
            customer.GSTIN,
            customer.EmailConsent,
            customer.WhatsAppConsent,
            totalCountInv,
            totalSpent,
            lastVisit,
            customer.IsActive,
            customer.CreatedAtUtc
        );
    }

    public async Task<List<CustomerLookupDto>> LookupCustomersAsync(string query, CancellationToken cancellationToken = default)
    {
        if (string.IsNullOrWhiteSpace(query))
        {
            return new List<CustomerLookupDto>();
        }

        var s = query.Trim().ToLower();
        var customerQuery = _customerRepository.Query()
            .Where(c => c.IsActive && (c.MobileNumber.StartsWith(s) || c.MobileNumber.Contains(s) || c.CustomerName.ToLower().Contains(s)));

        if (!IsSAdmin)
        {
            var companyId = RequireCompanyId();
            customerQuery = customerQuery.Where(c => c.CompanyId == companyId);
        }

        var customers = await customerQuery
            .OrderBy(c => c.CustomerName)
            .Take(10)
            .Select(c => new CustomerLookupDto(
                c.Id,
                c.CustomerName,
                c.MobileNumber,
                c.GSTIN,
                c.Email,
                c.WhatsAppNumber
            ))
            .ToListAsync(cancellationToken);

        return customers;
    }

    public async Task<CustomerDto> CreateCustomerAsync(CreateCustomerDto dto, CancellationToken cancellationToken = default)
    {
        await _createCustomerValidator.ValidateAndThrowAsync(dto, cancellationToken);

        var companyId = RequireCompanyId();
        var existing = await _customerRepository.FirstOrDefaultAsync(
            c => c.CompanyId == companyId && c.MobileNumber == dto.MobileNumber,
            cancellationToken);
        if (existing != null)
        {
            throw new InvalidOperationException($"Customer with mobile number '{dto.MobileNumber}' already exists.");
        }

        var customer = new Customer
        {
            CompanyId = companyId,
            ShopId = _currentUserService.ShopId,
            CustomerGuid = Guid.NewGuid(),
            CustomerName = dto.CustomerName.Trim(),
            MobileNumber = dto.MobileNumber.Trim(),
            WhatsAppNumber = !string.IsNullOrWhiteSpace(dto.WhatsAppNumber) ? dto.WhatsAppNumber.Trim() : dto.MobileNumber.Trim(),
            Email = !string.IsNullOrWhiteSpace(dto.Email) ? dto.Email.Trim() : null,
            Address = dto.Address?.Trim(),
            GSTIN = !string.IsNullOrWhiteSpace(dto.GSTIN) ? dto.GSTIN.Trim().ToUpperInvariant() : null,
            EmailConsent = dto.EmailConsent,
            WhatsAppConsent = dto.WhatsAppConsent,
            IsActive = true
        };

        await _customerRepository.AddAsync(customer, cancellationToken);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        _logger.LogInformation("Customer '{Name}' ({Mobile}) created successfully with ID #{Id}", customer.CustomerName, customer.MobileNumber, customer.Id);

        return new CustomerDto(
            customer.Id,
            customer.CustomerGuid,
            customer.CustomerName,
            customer.MobileNumber,
            customer.WhatsAppNumber,
            customer.Email,
            customer.Address,
            customer.GSTIN,
            customer.EmailConsent,
            customer.WhatsAppConsent,
            0,
            0m,
            null,
            customer.IsActive,
            customer.CreatedAtUtc
        );
    }

    public async Task<CustomerDto> UpdateCustomerAsync(long id, UpdateCustomerDto dto, CancellationToken cancellationToken = default)
    {
        await _updateCustomerValidator.ValidateAndThrowAsync(dto, cancellationToken);

        var updateQuery = _customerRepository.Query()
            .Include(c => c.Invoices.Where(i => i.InvoiceStatus != InvoiceStatus.Cancelled))
            .Where(c => c.Id == id);

        if (!IsSAdmin)
        {
            var companyId = RequireCompanyId();
            updateQuery = updateQuery.Where(c => c.CompanyId == companyId);
        }

        var customer = await updateQuery.FirstOrDefaultAsync(cancellationToken);

        if (customer == null)
        {
            throw new KeyNotFoundException($"Customer with ID {id} was not found.");
        }

        if (customer.MobileNumber != dto.MobileNumber)
        {
            var duplicate = await _customerRepository.FirstOrDefaultAsync(
                c => c.CompanyId == customer.CompanyId && c.MobileNumber == dto.MobileNumber && c.Id != id,
                cancellationToken);
            if (duplicate != null)
            {
                throw new InvalidOperationException($"Mobile number '{dto.MobileNumber}' is already registered to another customer.");
            }
        }

        customer.CustomerName = dto.CustomerName.Trim();
        customer.MobileNumber = dto.MobileNumber.Trim();
        customer.WhatsAppNumber = !string.IsNullOrWhiteSpace(dto.WhatsAppNumber) ? dto.WhatsAppNumber.Trim() : dto.MobileNumber.Trim();
        customer.Email = !string.IsNullOrWhiteSpace(dto.Email) ? dto.Email.Trim() : null;
        customer.Address = dto.Address?.Trim();
        customer.GSTIN = !string.IsNullOrWhiteSpace(dto.GSTIN) ? dto.GSTIN.Trim().ToUpperInvariant() : null;
        customer.EmailConsent = dto.EmailConsent;
        customer.WhatsAppConsent = dto.WhatsAppConsent;
        customer.IsActive = dto.IsActive;

        _customerRepository.Update(customer);
        await _unitOfWork.SaveChangesAsync(cancellationToken);

        var activeInvoices = customer.Invoices.ToList();
        var totalCountInv = activeInvoices.Count;
        var totalSpent = activeInvoices.Sum(i => i.GrandTotal);
        var lastVisit = activeInvoices.OrderByDescending(i => i.InvoiceDateUtc).FirstOrDefault()?.InvoiceDateUtc;

        return new CustomerDto(
            customer.Id,
            customer.CustomerGuid,
            customer.CustomerName,
            customer.MobileNumber,
            customer.WhatsAppNumber,
            customer.Email,
            customer.Address,
            customer.GSTIN,
            customer.EmailConsent,
            customer.WhatsAppConsent,
            totalCountInv,
            totalSpent,
            lastVisit,
            customer.IsActive,
            customer.CreatedAtUtc
        );
    }

    public async Task<CustomerPurchaseHistoryDto> GetCustomerPurchaseHistoryAsync(long id, CancellationToken cancellationToken = default)
    {
        var customer = await _customerRepository.GetByIdAsync(id, cancellationToken);
        if (customer == null || (!IsSAdmin && customer.CompanyId != RequireCompanyId()))
        {
            throw new KeyNotFoundException($"Customer with ID {id} was not found.");
        }

        var invoiceQuery = _invoiceRepository.Query()
            .Include(i => i.Items)
            .Where(i => i.CustomerId == id && i.InvoiceStatus != InvoiceStatus.Cancelled);

        if (!IsSAdmin)
        {
            var companyId = RequireCompanyId();
            invoiceQuery = invoiceQuery.Where(i => i.CompanyId == companyId);
            if (string.Equals(_currentUserService.Role, "Cashier", StringComparison.OrdinalIgnoreCase) && _currentUserService.ShopId.HasValue)
            {
                var shopId = _currentUserService.ShopId.Value;
                invoiceQuery = invoiceQuery.Where(i => i.ShopId == shopId);
            }
        }

        var invoices = await invoiceQuery
            .OrderByDescending(i => i.InvoiceDateUtc)
            .ToListAsync(cancellationToken);

        var invoiceDtos = invoices.Select(i => new CustomerInvoiceItemDto(
            i.Id,
            i.InvoiceNumber,
            i.InvoiceDateUtc,
            i.GrandTotal,
            i.PaymentStatus.ToString(),
            i.Items.Sum(it => it.Quantity)
        )).ToList();

        var totalSpent = invoices.Sum(i => i.GrandTotal);
        var firstVisit = invoices.OrderBy(i => i.InvoiceDateUtc).FirstOrDefault()?.InvoiceDateUtc;
        var lastVisit = invoices.OrderByDescending(i => i.InvoiceDateUtc).FirstOrDefault()?.InvoiceDateUtc;

        return new CustomerPurchaseHistoryDto(
            customer.Id,
            customer.CustomerName,
            customer.MobileNumber,
            customer.GSTIN,
            invoices.Count,
            totalSpent,
            firstVisit,
            lastVisit,
            invoiceDtos
        );
    }
}

