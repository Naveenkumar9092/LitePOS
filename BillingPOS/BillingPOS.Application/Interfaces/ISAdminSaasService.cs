using BillingPOS.Application.DTOs;

namespace BillingPOS.Application.Interfaces;

public interface ISAdminSaasService
{
    Task<ApiResponse<SAdminSaasOverviewDto>> GetSaasOverviewAsync(CancellationToken cancellationToken = default);
    Task<ApiResponse<List<SupportAccessGrantDto>>> GetSupportAccessGrantsAsync(CancellationToken cancellationToken = default);
    Task<ApiResponse<SupportAccessGrantDto>> GrantSupportAccessAsync(GrantSupportAccessDto dto, CancellationToken cancellationToken = default);
    Task<ApiResponse<SupportAccessGrantDto>> RevokeSupportAccessAsync(long grantId, CancellationToken cancellationToken = default);
    Task<ApiResponse<TenantRetentionResultDto>> ArchiveTenantWithRetentionAsync(long companyId, string reason, CancellationToken cancellationToken = default);
}
