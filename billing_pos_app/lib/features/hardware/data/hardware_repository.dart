import "dart:async";
import "dart:convert";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:billing_pos_app/core/constants/api_endpoints.dart";
import "package:billing_pos_app/core/network/api_response.dart";
import "package:billing_pos_app/core/network/dio_client.dart";
import "package:billing_pos_app/core/network/network_exceptions.dart";
import "package:billing_pos_app/core/storage/storage_service.dart";
import "package:billing_pos_app/features/company/data/company_repository.dart";
import "../models/printer_model.dart";
import "../models/receipt_design_model.dart";
import "../services/esc_pos_generator.dart";

final hardwareRepositoryProvider = Provider<HardwareRepository>((ref) {
  final dioClient = ref.watch(dioClientProvider);
  final storageService = ref.watch(storageServiceProvider);
  return HardwareRepository(dioClient, storageService);
});

class HardwareRepository {
  final DioClient _dioClient;
  final IStorageService? _storageService;

  HardwareRepository(this._dioClient, [this._storageService]);

  Future<String> _resolveTenantScopeKey() async {
    try {
      final userJson = await _storageService?.read("current_user_json");
      if (userJson != null && userJson.isNotEmpty) {
        final map = jsonDecode(userJson);
        if (map is Map<String, dynamic>) {
          final cid = map["companyId"];
          if (cid != null && cid.toString().isNotEmpty && cid.toString() != "0") {
            return cid.toString();
          }
        }
      }
      final lastCid = await _storageService?.read("last_active_company_id");
      if (lastCid != null && lastCid.isNotEmpty && lastCid != "null" && lastCid != "0") {
        return lastCid;
      }
    } catch (_) {}
    return "default";
  }

  Future<String> _printersCacheKey() async => "tenant_${await _resolveTenantScopeKey()}_cached_printers_list";
  Future<String> _receiptDesignCacheKey() async => "tenant_${await _resolveTenantScopeKey()}_receipt_design_config";

  Future<ApiResponse<List<PrinterConfigurationModel>>> getPrinters() async {
    // 1. FAST LOCAL-FIRST: Load cached printers from storage immediately (< 1ms)
    final localList = await _loadLocalPrinters();

    // 2. Background sync from server (unblocking UI!)
    unawaited(_syncRemotePrinters());

    return ApiResponse<List<PrinterConfigurationModel>>(
      success: true,
      message: "Loaded from local storage",
      data: localList,
    );
  }

  Future<void> _syncRemotePrinters() async {
    try {
      final existing = await _loadLocalPrinters();
      final design = await loadReceiptDesign();
      final response = await _dioClient.get(ApiEndpoints.hardwarePrinters);
      if (response.success && response.data != null) {
        final remoteList = (response.data as List)
            .map((item) => PrinterConfigurationModel.fromJson(item as Map<String, dynamic>))
            .toList();
        if (remoteList.isNotEmpty) {
          final syncedDesign = remoteList
              .firstWhere((r) => r.isDefault, orElse: () => remoteList.first)
              .receiptDesign;
          await _storageService?.write(await _receiptDesignCacheKey(), jsonEncode(syncedDesign.toJson()));
          // Merge local extended fields if server returned nulls
          final merged = remoteList.map((r) {
            final match = existing.where((e) =>
                e.id == r.id ||
                e.printerName.toLowerCase() == r.printerName.toLowerCase());
            if (match.isNotEmpty) {
              final local = match.first;
              return r.copyWith(
                printerModel: r.printerModel ?? local.printerModel,
                printAlignment: r.printAlignment,
                fontSize: r.fontSize,
                printDensity: r.printDensity,
                receiptDesign: r.receiptDesign,
              );
            }
            return r.copyWith(receiptDesign: design);
          }).toList();
          await _saveLocalPrinters(merged);
        }
      }
    } catch (_) {}
  }

  Future<ReceiptDesignModel> loadReceiptDesign() async {
    try {
      final designKey = await _receiptDesignCacheKey();
      final jsonStr = await _storageService?.read(designKey);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final decoded = jsonDecode(jsonStr);
        if (decoded is Map<String, dynamic>) {
          return ReceiptDesignModel.fromJson(decoded);
        }
      }
    } catch (_) {}
    final printers = await _loadLocalPrinters();
    if (printers.isNotEmpty) {
      final def = printers.firstWhere((p) => p.isDefault, orElse: () => printers.first);
      return def.receiptDesign;
    }
    return const ReceiptDesignModel();
  }

  Future<void> saveReceiptDesign(ReceiptDesignModel design) async {
    try {
      final designKey = await _receiptDesignCacheKey();
      await _storageService?.write(designKey, jsonEncode(design.toJson()));
      final printers = await _loadLocalPrinters();
      if (printers.isNotEmpty) {
        final updated = printers.map((p) {
          if (p.isDefault) {
            return p.copyWith(
              receiptDesign: design,
              printLogo: design.showShopLogo,
              printQrCode: design.showUpiQr,
              footerCustomText: design.thankYouMessage,
            );
          }
          return p;
        }).toList();
        await _saveLocalPrinters(updated);
      }
    } catch (_) {}
  }

  /// Saves or updates printer profile cleanly without duplicate configurations.
  Future<ApiResponse<PrinterConfigurationModel>> saveOrUpdatePrinter(
      PrinterConfigurationModel config) async {
    await saveReceiptDesign(config.receiptDesign);
    final existing = await _loadLocalPrinters();

    PrinterConfigurationModel? match;
    if (config.id > 0) {
      for (final p in existing) {
        if (p.id == config.id) {
          match = p;
          break;
        }
      }
    }
    match ??= existing.cast<PrinterConfigurationModel?>().firstWhere(
          (p) => p != null && p.printerName.trim().toLowerCase() == config.printerName.trim().toLowerCase(),
          orElse: () => null,
        );

    if (match != null) {
      return updatePrinter(match.id, config.copyWith(id: match.id));
    }
    return createPrinter(config);
  }

  Future<ApiResponse<PrinterConfigurationModel?>> getDefaultPrinter() async {
    final printers = await _loadLocalPrinters();
    final defaultP = printers.isEmpty
        ? null
        : printers.firstWhere((p) => p.isDefault, orElse: () => printers.first);
    return ApiResponse<PrinterConfigurationModel?>(
      success: true,
      message: "Default printer retrieved",
      data: defaultP,
    );
  }

  bool _isClientAuthOrValidationError(Object error) {
    if (error is NetworkException && error.statusCode != null) {
      final code = error.statusCode!;
      return code == 400 || code == 401 || code == 403 || code == 404 || code == 422;
    }
    return false;
  }

  PrinterConfigurationModel _mergeExtendedLocalFields(
    PrinterConfigurationModel serverModel,
    PrinterConfigurationModel localSource,
  ) {
    return serverModel.copyWith(
      printerModel: localSource.printerModel ?? serverModel.printerModel,
      printAlignment: localSource.printAlignment,
      fontSize: localSource.fontSize,
      printDensity: localSource.printDensity,
      receiptDesign: localSource.receiptDesign,
    );
  }

  Future<ApiResponse<PrinterConfigurationModel>> createPrinter(PrinterConfigurationModel config) async {
    try {
      final response = await _dioClient.post(
        ApiEndpoints.hardwarePrinters,
        data: config.toJson(),
      );
      if (response.success && response.data != null) {
        final serverModel = PrinterConfigurationModel.fromJson(response.data as Map<String, dynamic>);
        final merged = _mergeExtendedLocalFields(serverModel, config);
        await _appendLocalPrinter(merged);
        return ApiResponse<PrinterConfigurationModel>(
          success: true,
          message: response.message,
          data: merged,
        );
      }
      if (!response.success && response.message.isNotEmpty) {
        return ApiResponse<PrinterConfigurationModel>(
          success: false,
          message: response.message,
        );
      }
    } catch (e) {
      if (_isClientAuthOrValidationError(e)) {
        return ApiResponse<PrinterConfigurationModel>(
          success: false,
          message: e.toString(),
        );
      }
    }

    // Offline save fallback (network unreachable / timeout)
    final assignedId = DateTime.now().millisecondsSinceEpoch % 100000;
    final offlineModel = config.copyWith(id: assignedId);
    await _appendLocalPrinter(offlineModel);
    return ApiResponse<PrinterConfigurationModel>(
      success: true,
      message: "Printer saved locally",
      data: offlineModel,
    );
  }

  Future<ApiResponse<PrinterConfigurationModel>> updatePrinter(int id, PrinterConfigurationModel config) async {
    try {
      final response = await _dioClient.put(
        "${ApiEndpoints.hardwarePrinters}/$id",
        data: config.toJson(),
      );
      if (response.success && response.data != null) {
        final serverModel = PrinterConfigurationModel.fromJson(response.data as Map<String, dynamic>);
        final merged = _mergeExtendedLocalFields(serverModel, config);
        await _updateLocalPrinter(id, merged);
        return ApiResponse<PrinterConfigurationModel>(
          success: true,
          message: response.message,
          data: merged,
        );
      }
      if (!response.success && response.message.isNotEmpty) {
        return ApiResponse<PrinterConfigurationModel>(
          success: false,
          message: response.message,
        );
      }
    } catch (e) {
      if (_isClientAuthOrValidationError(e)) {
        return ApiResponse<PrinterConfigurationModel>(
          success: false,
          message: e.toString(),
        );
      }
    }

    await _updateLocalPrinter(id, config);
    return ApiResponse<PrinterConfigurationModel>(
      success: true,
      message: "Printer updated locally",
      data: config,
    );
  }

  Future<ApiResponse<void>> deletePrinter(int id) async {
    try {
      final response = await _dioClient.delete("${ApiEndpoints.hardwarePrinters}/$id");
      if (response.success) {
        await _deleteLocalPrinter(id);
        return ApiResponse<void>(success: true, message: "Printer deleted");
      }
      if (!response.success && response.message.isNotEmpty) {
        return ApiResponse<void>(success: false, message: response.message);
      }
    } catch (e) {
      if (_isClientAuthOrValidationError(e)) {
        return ApiResponse<void>(success: false, message: e.toString());
      }
    }

    await _deleteLocalPrinter(id);
    return ApiResponse<void>(success: true, message: "Printer deleted locally");
  }

  Future<ApiResponse<PrinterConfigurationModel>> setDefaultPrinter(int id) async {
    try {
      final response = await _dioClient.post("${ApiEndpoints.hardwarePrinters}/$id/set-default");
      if (response.success && response.data != null) {
        final model = PrinterConfigurationModel.fromJson(response.data as Map<String, dynamic>);
        await _setDefaultLocalPrinter(id);
        final updated = await _loadLocalPrinters();
        final merged = updated.firstWhere((p) => p.id == id, orElse: () => model);
        return ApiResponse<PrinterConfigurationModel>(
          success: true,
          message: response.message,
          data: merged,
        );
      }
      if (!response.success && response.message.isNotEmpty) {
        return ApiResponse<PrinterConfigurationModel>(success: false, message: response.message);
      }
    } catch (e) {
      if (_isClientAuthOrValidationError(e)) {
        return ApiResponse<PrinterConfigurationModel>(success: false, message: e.toString());
      }
    }

    final updated = await _setDefaultLocalPrinter(id);
    return ApiResponse<PrinterConfigurationModel>(
      success: true,
      message: "Default printer set locally",
      data: updated,
    );
  }

  Future<ApiResponse<TestPrintResultModel>> generateTestPrint({int? printerId}) async {
    try {
      final queryParams = printerId != null ? {"printerId": printerId} : null;
      final response = await _dioClient.post(
        ApiEndpoints.hardwareTestPrint,
        queryParameters: queryParams,
      );
      if (response.success && response.data != null) {
        final model = TestPrintResultModel.fromJson(response.data as Map<String, dynamic>);
        return ApiResponse<TestPrintResultModel>(
          success: true,
          message: response.message,
          data: model,
        );
      }
    } catch (_) {}

    // Pure Dart local receipt generator fallback
    final printers = await _loadLocalPrinters();
    final p = (printerId != null
        ? printers.firstWhere((x) => x.id == printerId, orElse: () => printers.first)
        : printers.first);
    final rawBytes = EscPosGenerator.buildTestReceipt(p);
    final preview = """
================================
            LISTPOS
           TEST PRINT
   Date: ${DateTime.now().toLocal().toString().split('.')[0]}
--------------------------------
Printer Name: ${p.printerName}
Connection:   ${p.connectionType.name.toUpperCase()}
Paper Width:  ${p.paperSize == PrinterPaperSize.mm58 ? '58mm (32 col)' : '80mm (48 col)'}
Auto-Cut:     ${p.autoCutReceipt ? 'Enabled' : 'Disabled'}
Cash Drawer:  ${p.openCashDrawer ? 'Enabled' : 'Disabled'}
--------------------------------
Thermal Printer Working Properly!
          Thank You!
================================
""";

    return ApiResponse<TestPrintResultModel>(
      success: true,
      message: "Test receipt generated in Dart",
      data: TestPrintResultModel(
        printerName: p.printerName,
        paperSize: p.paperSize,
        base64EscPosBytes: base64Encode(rawBytes),
        byteCount: rawBytes.length,
        plainTextPreview: preview,
        generatedAtUtc: DateTime.now().toUtc(),
      ),
    );
  }

  Future<ApiResponse<CashDrawerCommandModel>> openCashDrawer() async {
    try {
      final response = await _dioClient.post(ApiEndpoints.hardwareOpenDrawer);
      if (response.success && response.data != null) {
        final model = CashDrawerCommandModel.fromJson(response.data as Map<String, dynamic>);
        return ApiResponse<CashDrawerCommandModel>(
          success: true,
          message: response.message,
          data: model,
        );
      }
    } catch (_) {}

    return ApiResponse<CashDrawerCommandModel>(
      success: true,
      message: "Cash drawer command generated",
      data: CashDrawerCommandModel(
        commandName: "Standard ESC/POS Pulse",
        base64EscPosBytes: base64Encode(EscPosGenerator.openCashDrawer),
        hexString: "1B 70 00 19 FA",
      ),
    );
  }

  Future<ApiResponse<ReceiptPrintResultModel>> getInvoiceReceipt(int invoiceId, {int? printerId}) async {
    try {
      final queryParams = printerId != null ? {"printerId": printerId} : null;
      final response = await _dioClient.get(
        "${ApiEndpoints.hardwareReceipt}/$invoiceId",
        queryParameters: queryParams,
      );
      if (response.success && response.data != null) {
        final model = ReceiptPrintResultModel.fromJson(response.data as Map<String, dynamic>);
        return ApiResponse<ReceiptPrintResultModel>(
          success: true,
          message: response.message,
          data: model,
        );
      }
    } catch (_) {}

    return ApiResponse<ReceiptPrintResultModel>(
      success: false,
      message: "Invoice receipt generation unavailable offline.",
    );
  }

  // ─── LOCAL STORAGE HELPERS ─────────────────────────────────────────

  Future<List<PrinterConfigurationModel>> _loadLocalPrinters() async {
    try {
      final cacheKey = await _printersCacheKey();
      final jsonStr = await _storageService?.read(cacheKey);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        final decoded = jsonDecode(jsonStr) as List;
        final list = decoded.map((e) => PrinterConfigurationModel.fromJson(e as Map<String, dynamic>)).toList();

        // Auto-fix typo in B0:0D -> B0:8D if present in local storage
        bool needsSave = false;
        final fixedList = list.map((p) {
          if (p.bluetoothMacAddress == "66:32:35:57:B0:0D") {
            needsSave = true;
            return p.copyWith(bluetoothMacAddress: "66:32:35:57:B0:8D");
          }
          return p;
        }).toList();

        if (needsSave) {
          await _saveLocalPrinters(fixedList);
          return fixedList;
        }

        // Auto-upgrade legacy cache if it only contains the old dummy 192.168.1.100 Network printer
        final isOldDummyOnly = list.length == 1 &&
            list.first.ipAddress == "192.168.1.100" &&
            list.first.connectionType == PrinterConnectionType.network;
        if (list.isNotEmpty && !isOldDummyOnly) return list;
      }
    } catch (_) {}

    const bluetoothPrinter = PrinterConfigurationModel(
      id: 1,
      printerName: "LS (PMN-1.5-EC2518)",
      connectionType: PrinterConnectionType.bluetooth,
      bluetoothMacAddress: "66:32:35:57:B0:8D",
      paperSize: PrinterPaperSize.mm58,
      characterColumns: 32,
      isDefault: true,
      autoCutReceipt: true,
      openCashDrawer: false,
      printQrCode: true,
      printCopies: 1,
      isActive: true,
    );
    const networkPrinter = PrinterConfigurationModel(
      id: 2,
      printerName: "Counter Thermal 80mm",
      connectionType: PrinterConnectionType.network,
      ipAddress: "192.168.1.100",
      port: 9100,
      paperSize: PrinterPaperSize.mm80,
      characterColumns: 48,
      isDefault: false,
      autoCutReceipt: true,
      openCashDrawer: true,
      printQrCode: true,
      printCopies: 1,
      isActive: true,
    );
    final initialList = [bluetoothPrinter, networkPrinter];
    await _saveLocalPrinters(initialList);
    return initialList;
  }

  Future<void> _saveLocalPrinters(List<PrinterConfigurationModel> list) async {
    try {
      final cacheKey = await _printersCacheKey();
      final jsonStr = jsonEncode(list.map((e) => e.toJson()).toList());
      await _storageService?.write(cacheKey, jsonStr);
    } catch (_) {}
  }

  Future<void> _appendLocalPrinter(PrinterConfigurationModel item) async {
    final list = await _loadLocalPrinters();
    final updated = List<PrinterConfigurationModel>.from(list);
    // Avoid duplicates with the same printer name or same id
    final dupIdx = updated.indexWhere((p) =>
        p.id == item.id ||
        p.printerName.trim().toLowerCase() == item.printerName.trim().toLowerCase());
    if (item.isDefault) {
      for (var i = 0; i < updated.length; i++) {
        updated[i] = updated[i].copyWith(isDefault: false);
      }
    }
    if (dupIdx != -1) {
      updated[dupIdx] = item;
    } else {
      updated.add(item);
    }
    await _saveLocalPrinters(updated);
  }

  Future<void> _updateLocalPrinter(int id, PrinterConfigurationModel item) async {
    final list = await _loadLocalPrinters();
    final updated = List<PrinterConfigurationModel>.from(list);
    final idx = updated.indexWhere((p) => p.id == id);
    if (item.isDefault) {
      for (var i = 0; i < updated.length; i++) {
        updated[i] = updated[i].copyWith(isDefault: false);
      }
    }
    if (idx != -1) {
      updated[idx] = item;
    } else {
      updated.add(item);
    }
    await _saveLocalPrinters(updated);
  }

  Future<void> _deleteLocalPrinter(int id) async {
    final list = await _loadLocalPrinters();
    final updated = list.where((p) => p.id != id).toList();
    if (updated.isNotEmpty && !updated.any((p) => p.isDefault)) {
      updated[0] = updated[0].copyWith(isDefault: true);
    }
    await _saveLocalPrinters(updated);
  }

  Future<PrinterConfigurationModel?> _setDefaultLocalPrinter(int id) async {
    final list = await _loadLocalPrinters();
    final updated = <PrinterConfigurationModel>[];
    PrinterConfigurationModel? defaultP;
    for (final p in list) {
      if (p.id == id) {
        final target = p.copyWith(isDefault: true);
        defaultP = target;
        updated.add(target);
      } else {
        updated.add(p.copyWith(isDefault: false));
      }
    }
    await _saveLocalPrinters(updated);
    return defaultP;
  }
}
