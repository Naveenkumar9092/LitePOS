using BillingPOS.Application.DTOs;

namespace BillingPOS.Application.Interfaces;

public interface IBranchService
{
    Task<ApiResponse<List<BranchDto>>> GetBranchesAsync(long? companyId = null, CancellationToken cancellationToken = default);
    Task<ApiResponse<BranchDto>> GetBranchByIdAsync(long branchId, CancellationToken cancellationToken = default);
    Task<ApiResponse<BranchDto>> CreateBranchAsync(CreateBranchDto dto, CancellationToken cancellationToken = default);
    Task<ApiResponse<BranchDto>> UpdateBranchAsync(long branchId, UpdateBranchDto dto, CancellationToken cancellationToken = default);
    Task<ApiResponse<EffectiveConfigurationDto>> GetEffectiveConfigurationAsync(long? branchId = null, CancellationToken cancellationToken = default);
}
