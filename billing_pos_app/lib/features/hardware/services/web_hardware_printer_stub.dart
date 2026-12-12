import "dart:typed_data";
import "../models/discovered_printer_model.dart";

bool get isWebSerialSupported => false;
bool get isWebUsbSupported => false;

Future<bool> hasGrantedWebSerialPort() async => false;

Future<bool> hasGrantedWebUsbDevice() async => false;

Future<List<DiscoveredPrinterModel>> scanWebSerialPrinters({bool promptUser = true}) async => [];

Future<List<DiscoveredPrinterModel>> scanWebUsbPrinters({bool promptUser = true}) async => [];

Future<bool> printWebSerial(Uint8List data, {String? address}) async => false;

Future<bool> printWebUsb(Uint8List data, {String? address}) async => false;
