using BillingPOS.Application.DTOs;

namespace BillingPOS.Application.Interfaces;

public interface IApplicationService
{
    Task<ApiResponse<List<ApplicationDto>>> GetApplicationsAsync(CancellationToken cancellationToken = default);
    Task<ApiResponse<ApplicationDto>> GetApplicationByIdAsync(long id, CancellationToken cancellationToken = default);
    Task<ApiResponse<ApplicationDto>> CreateApplicationAsync(CreateApplicationDto dto, CancellationToken cancellationToken = default);
    Task<ApiResponse<ApplicationDto>> UpdateApplicationAsync(long id, UpdateApplicationDto dto, CancellationToken cancellationToken = default);
    Task<ApiResponse<bool>> UpdateApplicationStatusAsync(long id, bool isActive, CancellationToken cancellationToken = default);
}
