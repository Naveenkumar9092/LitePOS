// Browser Web Serial (Bluetooth SPP COM13 / USB-Serial) & WebUSB helper for PulsePOS / LitePOS
(function () {
  window._liteposSerialPort = null;
  window._liteposUsbDevice = null;

  function toUint8Array(data) {
    if (data instanceof Uint8Array) return data;
    if (Array.isArray(data)) return new Uint8Array(data);
    if (data && data.buffer) return new Uint8Array(data.buffer);
    return new Uint8Array(0);
  }

  function formatSerialLabel(port, index) {
    try {
      const info = typeof port.getInfo === "function" ? port.getInfo() : {};
      if (info && info.usbVendorId !== undefined) {
        const vid = info.usbVendorId.toString(16).toUpperCase().padStart(4, "0");
        const pid = (info.usbProductId || 0).toString(16).toUpperCase().padStart(4, "0");
        return `USB Serial Printer #${index + 1} (VID:${vid} PID:${pid})`;
      }
    } catch (_) {}
    return `Bluetooth / Serial COM Port #${index + 1} (LS COM13)`;
  }

  window.LitePosWebPrinter = {
    isSerialSupported: function () {
      return typeof navigator !== "undefined" && "serial" in navigator;
    },

    hasGrantedSerialPort: async function () {
      if (!("serial" in navigator)) return false;
      try {
        if (window._liteposSerialPort) return true;
        const ports = await navigator.serial.getPorts();
        return Array.isArray(ports) && ports.length > 0;
      } catch (_) {
        return false;
      }
    },

    isUsbSupported: function () {
      return typeof navigator !== "undefined" && "usb" in navigator;
    },

    hasGrantedUsbDevice: async function () {
      if (!("usb" in navigator)) return false;
      try {
        if (window._liteposUsbDevice) return true;
        const devices = await navigator.usb.getDevices();
        return Array.isArray(devices) && devices.length > 0;
      } catch (_) {
        return false;
      }
    },

    scanSerial: async function (promptUser) {
      if (!("serial" in navigator)) {
        throw new Error("Web Serial is not supported in this browser. Open in Chrome or Edge.");
      }

      if (promptUser) {
        try {
          const picked = await navigator.serial.requestPort();
          if (picked) {
            window._liteposSerialPort = picked;
          }
        } catch (err) {
          if (err && err.name !== "NotFoundError") {
            console.warn("Web Serial requestPort warning:", err);
          }
        }
      }

      const ports = await navigator.serial.getPorts();
      if (ports.length === 0 && window._liteposSerialPort) {
        ports.push(window._liteposSerialPort);
      }

      return ports.map((port, idx) => ({
        name: formatSerialLabel(port, idx),
        address: `WEB_SERIAL:${idx}`,
        extraInfo: "Web Serial COM Port",
      }));
    },

    printSerial: async function (bytesInput, address) {
      if (!("serial" in navigator)) {
        throw new Error("Web Serial API unavailable. Use Google Chrome or Microsoft Edge.");
      }

      let ports = await navigator.serial.getPorts();
      let port = null;

      if (address && typeof address === "string" && address.startsWith("WEB_SERIAL:")) {
        const idx = parseInt(address.split(":")[1], 10);
        if (!Number.isNaN(idx) && ports[idx]) {
          port = ports[idx];
        }
      }

      if (!port && window._liteposSerialPort) {
        port = window._liteposSerialPort;
      }
      if (!port && ports.length > 0) {
        port = ports[0];
      }

      if (!port) {
        try {
          port = await navigator.serial.requestPort();
          window._liteposSerialPort = port;
        } catch (err) {
          throw new Error(
            "No Bluetooth/Serial COM port selected. Click 'Scan Bluetooth' and pick COM13 (LS) in Chrome."
          );
        }
      }

      const data = toUint8Array(bytesInput);
      if (data.length === 0) return true;

      let openedHere = false;
      if (!port.writable) {
        try {
          await port.open({ baudRate: 9600 });
          openedHere = true;
        } catch (err) {
          const msg = err && err.message ? err.message : String(err);
          throw new Error(
            `Could not open COM port (${msg}). Ensure 'LS' printer power is ON and Bluetooth is connected.`
          );
        }
      }

      let writer = null;
      try {
        writer = port.writable.getWriter();
        const chunkSize = 512;
        for (let offset = 0; offset < data.length; offset += chunkSize) {
          const chunk = data.slice(offset, Math.min(offset + chunkSize, data.length));
          await writer.write(chunk);
          await new Promise((r) => setTimeout(r, 15));
        }
        await new Promise((r) => setTimeout(r, 250));
        return true;
      } finally {
        if (writer) {
          try {
            writer.releaseLock();
          } catch (_) {}
        }
        if (openedHere) {
          try {
            await port.close();
          } catch (_) {}
        }
      }
    },

    scanUsb: async function (promptUser) {
      if (!("usb" in navigator)) {
        return [];
      }

      if (promptUser) {
        try {
          const picked = await navigator.usb.requestDevice({ filters: [] });
          if (picked) {
            window._liteposUsbDevice = picked;
          }
        } catch (err) {
          if (err && err.name !== "NotFoundError") {
            console.warn("WebUSB requestDevice warning:", err);
          }
        }
      }

      const devices = await navigator.usb.getDevices();
      return devices.map((d) => ({
        name: d.productName || "USB Thermal Printer",
        address: `WEB_USB:${d.vendorId}:${d.productId}`,
        vendorId: d.vendorId,
        productId: d.productId,
      }));
    },

    printUsb: async function (bytesInput, address) {
      if (!("usb" in navigator)) {
        throw new Error("WebUSB is not supported in this browser. Use System Print or Web Serial.");
      }

      const devices = await navigator.usb.getDevices();
      let device = null;

      if (address && typeof address === "string" && address.startsWith("WEB_USB:")) {
        const parts = address.split(":");
        const vid = parseInt(parts[1], 10);
        const pid = parseInt(parts[2], 10);
        device = devices.find((d) => d.vendorId === vid && d.productId === pid) || null;
      }
      if (!device && window._liteposUsbDevice) {
        device = window._liteposUsbDevice;
      }
      if (!device && devices.length > 0) {
        device = devices[0];
      }

      if (!device) {
        try {
          device = await navigator.usb.requestDevice({ filters: [] });
          window._liteposUsbDevice = device;
        } catch (err) {
          throw new Error("No USB printer selected in Chrome.");
        }
      }

      const data = toUint8Array(bytesInput);
      try {
        await device.open();
        if (device.configuration === null) {
          await device.selectConfiguration(1);
        }

        let targetInterface = null;
        let outEndpoint = null;

        for (const iface of device.configuration.interfaces) {
          for (const alt of iface.alternates) {
            const ep = alt.endpoints.find((e) => e.direction === "out" && e.type === "bulk");
            if (ep && (alt.interfaceClass === 7 || !targetInterface)) {
              targetInterface = iface;
              outEndpoint = ep;
              if (alt.interfaceClass === 7) break;
            }
          }
          if (targetInterface && outEndpoint) break;
        }

        if (!targetInterface || !outEndpoint) {
          throw new Error("No bulk OUT endpoint found on selected USB device.");
        }

        await device.claimInterface(targetInterface.interfaceNumber);
        const chunkSize = 512;
        for (let offset = 0; offset < data.length; offset += chunkSize) {
          const chunk = data.slice(offset, Math.min(offset + chunkSize, data.length));
          await device.transferOut(outEndpoint.endpointNumber, chunk);
        }
        await device.releaseInterface(targetInterface.interfaceNumber);
        return true;
      } catch (err) {
        const msg = err && err.message ? err.message : String(err);
        if (msg.toLowerCase().includes("access denied") || err.name === "SecurityError") {
          throw new Error(
            "USB interface is locked by Windows 'usbprint.sys' driver. Use Bluetooth COM13 (Scan Bluetooth) or add 'Generic / Text Only' on USB001 in Windows Printers and use Print Receipt."
          );
        }
        throw new Error(`USB print error: ${msg}`);
      } finally {
        try {
          if (device.opened) await device.close();
        } catch (_) {}
      }
    },
  };
})();
