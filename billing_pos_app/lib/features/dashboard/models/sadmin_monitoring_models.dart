class ApplicationMonitoringItem {
  final int appId;
  final String appName;
  final String appCode;
  final bool isActive;
  final String version;
  final int companyCount;

  const ApplicationMonitoringItem({
    required this.appId,
    required this.appName,
    required this.appCode,
    required this.isActive,
    required this.version,
    required this.companyCount,
  });

  factory ApplicationMonitoringItem.fromJson(Map<String, dynamic> json) {
    return ApplicationMonitoringItem(
      appId: (json["appId"] as num?)?.toInt() ?? 0,
      appName: json["appName"] as String? ?? "",
      appCode: json["appCode"] as String? ?? "",
      isActive: json["isActive"] as bool? ?? true,
      version: json["version"] as String? ?? "1.0.0",
      companyCount: (json["companyCount"] as num?)?.toInt() ?? 0,
    );
  }
}

class CompanyOperationalSummary {
  final int companyId;
  final String companyName;
  final bool isActive;
  final int totalBranches;
  final int activeBranches;
  final int inactiveBranches;

  const CompanyOperationalSummary({
    required this.companyId,
    required this.companyName,
    required this.isActive,
    required this.totalBranches,
    required this.activeBranches,
    required this.inactiveBranches,
  });

  factory CompanyOperationalSummary.fromJson(Map<String, dynamic> json) {
    return CompanyOperationalSummary(
      companyId: (json["companyId"] as num?)?.toInt() ?? 0,
      companyName: json["companyName"] as String? ?? "",
      isActive: json["isActive"] as bool? ?? true,
      totalBranches: (json["totalBranches"] as num?)?.toInt() ?? 0,
      activeBranches: (json["activeBranches"] as num?)?.toInt() ?? 0,
      inactiveBranches: (json["inactiveBranches"] as num?)?.toInt() ?? 0,
    );
  }
}

class CompanyBranchMonitoring {
  final int totalCompanies;
  final int activeCompanies;
  final int inactiveCompanies;
  final int totalBranches;
  final int activeBranches;
  final int inactiveBranches;
  final List<CompanyOperationalSummary> companies;

  const CompanyBranchMonitoring({
    required this.totalCompanies,
    required this.activeCompanies,
    required this.inactiveCompanies,
    required this.totalBranches,
    required this.activeBranches,
    required this.inactiveBranches,
    required this.companies,
  });

  factory CompanyBranchMonitoring.fromJson(Map<String, dynamic> json) {
    return CompanyBranchMonitoring(
      totalCompanies: (json["totalCompanies"] as num?)?.toInt() ?? 0,
      activeCompanies: (json["activeCompanies"] as num?)?.toInt() ?? 0,
      inactiveCompanies: (json["inactiveCompanies"] as num?)?.toInt() ?? 0,
      totalBranches: (json["totalBranches"] as num?)?.toInt() ?? 0,
      activeBranches: (json["activeBranches"] as num?)?.toInt() ?? 0,
      inactiveBranches: (json["inactiveBranches"] as num?)?.toInt() ?? 0,
      companies: (json["companies"] as List<dynamic>?)
              ?.map((e) => CompanyOperationalSummary.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );
  }
}

class EndpointMetric {
  final String method;
  final String path;
  final int requestCount;
  final int failedCount;
  final double avgResponseMs;
  final int lastStatusCode;

  const EndpointMetric({
    required this.method,
    required this.path,
    required this.requestCount,
    required this.failedCount,
    required this.avgResponseMs,
    required this.lastStatusCode,
  });

  factory EndpointMetric.fromJson(Map<String, dynamic> json) {
    return EndpointMetric(
      method: json["method"] as String? ?? "GET",
      path: json["path"] as String? ?? "/",
      requestCount: (json["requestCount"] as num?)?.toInt() ?? 0,
      failedCount: (json["failedCount"] as num?)?.toInt() ?? 0,
      avgResponseMs: (json["avgResponseMs"] as num?)?.toDouble() ?? 0.0,
      lastStatusCode: (json["lastStatusCode"] as num?)?.toInt() ?? 200,
    );
  }
}

class ApiMonitoringMetrics {
  final int totalRequests;
  final int failedRequests;
  final double averageResponseMs;
  final List<EndpointMetric> endpoints;

  const ApiMonitoringMetrics({
    required this.totalRequests,
    required this.failedRequests,
    required this.averageResponseMs,
    required this.endpoints,
  });

  factory ApiMonitoringMetrics.fromJson(Map<String, dynamic> json) {
    return ApiMonitoringMetrics(
      totalRequests: (json["totalRequests"] as num?)?.toInt() ?? 0,
      failedRequests: (json["failedRequests"] as num?)?.toInt() ?? 0,
      averageResponseMs: (json["averageResponseMs"] as num?)?.toDouble() ?? 0.0,
      endpoints: (json["endpoints"] as List<dynamic>?)
              ?.map((e) => EndpointMetric.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );
  }
}

class SystemMonitoringStatus {
  final bool databaseConnected;
  final String databaseProvider;
  final String environment;
  final String version;
  final String uptime;
  final String backgroundJobStatus;
  final String? lastBackupUtc;
  final List<String> alerts;

  const SystemMonitoringStatus({
    required this.databaseConnected,
    required this.databaseProvider,
    required this.environment,
    required this.version,
    required this.uptime,
    required this.backgroundJobStatus,
    this.lastBackupUtc,
    required this.alerts,
  });

  factory SystemMonitoringStatus.fromJson(Map<String, dynamic> json) {
    return SystemMonitoringStatus(
      databaseConnected: json["databaseConnected"] as bool? ?? true,
      databaseProvider: json["databaseProvider"] as String? ?? "PostgreSQL",
      environment: json["environment"] as String? ?? "Production",
      version: json["version"] as String? ?? "1.0.0",
      uptime: json["uptime"] as String? ?? "0h 0m",
      backgroundJobStatus: json["backgroundJobStatus"] as String? ?? "Operational",
      lastBackupUtc: json["lastBackupUtc"]?.toString(),
      alerts: (json["alerts"] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const [],
    );
  }
}

class SAdminPlatformMonitoringOverview {
  final List<ApplicationMonitoringItem> applications;
  final CompanyBranchMonitoring companyBranch;
  final ApiMonitoringMetrics apiHealth;
  final SystemMonitoringStatus systemHealth;

  const SAdminPlatformMonitoringOverview({
    required this.applications,
    required this.companyBranch,
    required this.apiHealth,
    required this.systemHealth,
  });

  factory SAdminPlatformMonitoringOverview.fromJson(Map<String, dynamic> json) {
    return SAdminPlatformMonitoringOverview(
      applications: (json["applications"] as List<dynamic>?)
              ?.map((e) => ApplicationMonitoringItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      companyBranch: CompanyBranchMonitoring.fromJson(
        (json["companyBranch"] as Map<String, dynamic>?) ?? const {},
      ),
      apiHealth: ApiMonitoringMetrics.fromJson(
        (json["apiHealth"] as Map<String, dynamic>?) ?? const {},
      ),
      systemHealth: SystemMonitoringStatus.fromJson(
        (json["systemHealth"] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }
}

class LoginHistoryItem {
  final int id;
  final int? userId;
  final String username;
  final String userRole;
  final int? companyId;
  final int? branchId;
  final String loginAtUtc;
  final String? ipAddress;
  final String? deviceId;
  final bool isSuccess;
  final String? failureReason;
  final String sessionStatus;

  const LoginHistoryItem({
    required this.id,
    this.userId,
    required this.username,
    required this.userRole,
    this.companyId,
    this.branchId,
    required this.loginAtUtc,
    this.ipAddress,
    this.deviceId,
    required this.isSuccess,
    this.failureReason,
    required this.sessionStatus,
  });

  factory LoginHistoryItem.fromJson(Map<String, dynamic> json) {
    return LoginHistoryItem(
      id: (json["id"] as num?)?.toInt() ?? 0,
      userId: (json["userId"] as num?)?.toInt(),
      username: json["username"] as String? ?? "",
      userRole: json["userRole"] as String? ?? "Unknown",
      companyId: (json["companyId"] as num?)?.toInt(),
      branchId: (json["branchId"] as num?)?.toInt(),
      loginAtUtc: json["loginAtUtc"]?.toString() ?? "",
      ipAddress: json["ipAddress"] as String?,
      deviceId: json["deviceId"] as String?,
      isSuccess: json["isSuccess"] as bool? ?? false,
      failureReason: json["failureReason"] as String?,
      sessionStatus: json["sessionStatus"] as String? ?? "Unknown",
    );
  }
}

class PlatformAuditLogItem {
  final int id;
  final String actorUsername;
  final String actorRole;
  final String action;
  final String targetEntity;
  final int? companyId;
  final int? branchId;
  final String? previousValues;
  final String? updatedValues;
  final String occurredAtUtc;

  const PlatformAuditLogItem({
    required this.id,
    required this.actorUsername,
    required this.actorRole,
    required this.action,
    required this.targetEntity,
    this.companyId,
    this.branchId,
    this.previousValues,
    this.updatedValues,
    required this.occurredAtUtc,
  });

  factory PlatformAuditLogItem.fromJson(Map<String, dynamic> json) {
    return PlatformAuditLogItem(
      id: (json["id"] as num?)?.toInt() ?? 0,
      actorUsername: json["actorUsername"] as String? ?? "System",
      actorRole: json["actorRole"] as String? ?? "System",
      action: json["action"] as String? ?? "",
      targetEntity: json["targetEntity"] as String? ?? "",
      companyId: (json["companyId"] as num?)?.toInt(),
      branchId: (json["branchId"] as num?)?.toInt(),
      previousValues: json["previousValues"] as String?,
      updatedValues: json["updatedValues"] as String?,
      occurredAtUtc: json["occurredAtUtc"]?.toString() ?? "",
    );
  }
}
