import "dart:js_interop";
import "dart:js_interop_unsafe";
import "dart:typed_data";
import "../models/discovered_printer_model.dart";
import "../models/printer_model.dart";

JSObject? get _bridge {
  final prop = globalContext.getProperty("LitePosWebPrinter".toJS);
  if (prop == null || prop.isUndefinedOrNull) return null;
  return prop as JSObject;
}

bool get isWebSerialSupported {
  final bridge = _bridge;
  if (bridge == null) return false;
  final res = bridge.callMethod<JSBoolean>("isSerialSupported".toJS);
  return res.toDart;
}

bool get isWebUsbSupported {
  final bridge = _bridge;
  if (bridge == null) return false;
  final res = bridge.callMethod<JSBoolean>("isUsbSupported".toJS);
  return res.toDart;
}

Future<bool> hasGrantedWebSerialPort() async {
  final bridge = _bridge;
  if (bridge == null) return false;
  try {
    final promise = bridge.callMethod<JSPromise<JSAny?>>("hasGrantedSerialPort".toJS);
    final res = (await promise.toDart)?.dartify();
    return res == true;
  } catch (_) {
    return false;
  }
}

Future<bool> hasGrantedWebUsbDevice() async {
  final bridge = _bridge;
  if (bridge == null) return false;
  try {
    final promise = bridge.callMethod<JSPromise<JSAny?>>("hasGrantedUsbDevice".toJS);
    final res = (await promise.toDart)?.dartify();
    return res == true;
  } catch (_) {
    return false;
  }
}

Future<List<DiscoveredPrinterModel>> scanWebSerialPrinters({bool promptUser = true}) async {
  final bridge = _bridge;
  if (bridge == null) {
    throw Exception("Web Serial bridge is not loaded. Refresh browser page.");
  }
  final promise = bridge.callMethodVarArgs<JSPromise<JSAny?>>(
    "scanSerial".toJS,
    [promptUser.toJS],
  );
  final raw = (await promise.toDart)?.dartify();
  if (raw is! List) return [];
  return raw.map((item) {
    final map = Map<String, dynamic>.from(item as Map);
    return DiscoveredPrinterModel(
      name: map["name"]?.toString() ?? "Serial COM Printer",
      address: map["address"]?.toString() ?? "WEB_SERIAL:0",
      connectionType: PrinterConnectionType.bluetooth,
      isOnline: true,
      extraInfo: map["extraInfo"]?.toString(),
    );
  }).toList();
}

Future<List<DiscoveredPrinterModel>> scanWebUsbPrinters({bool promptUser = true}) async {
  final bridge = _bridge;
  if (bridge == null) return [];
  final promise = bridge.callMethodVarArgs<JSPromise<JSAny?>>(
    "scanUsb".toJS,
    [promptUser.toJS],
  );
  final raw = (await promise.toDart)?.dartify();
  if (raw is! List) return [];
  return raw.map((item) {
    final map = Map<String, dynamic>.from(item as Map);
    return DiscoveredPrinterModel.fromMap(map, PrinterConnectionType.usb);
  }).toList();
}

Future<bool> printWebSerial(Uint8List data, {String? address}) async {
  final bridge = _bridge;
  if (bridge == null) {
    throw Exception("Web Serial bridge not loaded. Hard refresh (Ctrl+Shift+R) Chrome.");
  }
  final promise = bridge.callMethodVarArgs<JSPromise<JSAny?>>(
    "printSerial".toJS,
    [data.toJS, (address ?? "").toJS],
  );
  final res = (await promise.toDart)?.dartify();
  return res == true;
}

Future<bool> printWebUsb(Uint8List data, {String? address}) async {
  final bridge = _bridge;
  if (bridge == null) {
    throw Exception("WebUSB bridge not loaded. Hard refresh (Ctrl+Shift+R) Chrome.");
  }
  final promise = bridge.callMethodVarArgs<JSPromise<JSAny?>>(
    "printUsb".toJS,
    [data.toJS, (address ?? "").toJS],
  );
  final res = (await promise.toDart)?.dartify();
  return res == true;
}
