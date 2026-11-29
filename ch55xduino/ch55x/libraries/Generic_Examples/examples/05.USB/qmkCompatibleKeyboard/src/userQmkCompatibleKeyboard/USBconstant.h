#ifndef __USB_CONST_DATA_H__
#define __USB_CONST_DATA_H__

// clang-format off
#include <stdint.h>
#include "include/ch5xx.h"
#include "include/ch5xx_usb.h"
#include "usbCommonDescriptors/StdDescriptors.h"
#include "usbCommonDescriptors/HIDClassCommon.h"
// clang-format on

#define EP0_ADDR 0
#define EP1_ADDR 10
#define EP2_ADDR 138

#define KEYBOARD_EPADDR 0x81
#define KEYBOARD_LED_EPADDR 0x01
// EP1 IN/OUT wMaxPacketSize. The keyboard/consumer INPUT reports are 9 bytes
// (report ID + 8), but 9 is NOT a power of two: xHCI hosts only accept
// power-of-two interrupt wMaxPacketSize values (8/16/32/64), clamp 9 down to
// 8, and then reject every 9-byte IN packet without a handshake - the armed
// report is never taken and the keyboard appears dead on Intel xHCI machines.
// 16 = power of two >= 9. (Found via endpoint telemetry on 2026-11-28.)
#define KEYBOARD_MOUSE_EPSIZE 16
#define RAW_IN_EPADDR 0x82
#define RAW_OUT_EPADDR 0x02
#define RAW_EPSIZE 32

/** Type define for the device configuration descriptor structure. This must be
 * defined in the application code, as the configuration descriptor contains
 * several sub-descriptors which vary between devices, and which describe the
 * device's usage to the host.
 */
typedef struct {
  USB_Descriptor_Configuration_Header_t Config;

  // Keyboard HID Interface
  USB_Descriptor_Interface_t HID_Interface;
  USB_HID_Descriptor_HID_t HID_KeyboardHID;
  USB_Descriptor_Endpoint_t HID_ReportINEndpoint;
  USB_Descriptor_Endpoint_t HID_ReportOUTEndpoint;
  USB_Descriptor_Interface_t HID_RawInterface;
  USB_HID_Descriptor_HID_t HID_RawDescriptor;
  USB_Descriptor_Endpoint_t HID_RawReportINEndpoint;
  USB_Descriptor_Endpoint_t HID_RawReportOUTEndpoint;
} USB_Descriptor_Configuration_t;

extern __code USB_Descriptor_Device_t DeviceDescriptor;
extern __code USB_Descriptor_Configuration_t ConfigurationDescriptor;
extern __code uint8_t ReportDescriptor[];
extern __code uint8_t RawHIDReportDescriptor[];
extern __code uint8_t LanguageDescriptor[];
extern __code uint16_t SerialDescriptor[];
extern __code uint16_t ProductDescriptor[];
extern __code uint16_t ManufacturerDescriptor[];

#endif
