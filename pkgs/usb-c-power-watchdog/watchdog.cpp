#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/IOKitLib.h>
#include <cstdint>
#include <cstdio>
#include <ctime>

namespace {

constexpr uint64_t ownChip = 0;
constexpr uint8_t taskResultRegister = 0x09;
constexpr uint8_t statusRegister = 0x1a;
constexpr uint8_t powerDeliveryStatusRegister = 0x40;
constexpr uint8_t receivedSourceCapabilitiesRegister = 0x30;
constexpr uint8_t connectionStatusRegister = 0x3f;
constexpr uint8_t connectedAsPowerSink = 0x03;
constexpr uint8_t powerContractMask = 0x0c;
constexpr uint8_t powerDeliveryContract = 0x0c;
constexpr uint8_t sourceCapabilityCountMask = 0x07;
constexpr uint8_t taskResultCodeMask = 0x0f;

constexpr uint32_t fourCharacterCode(const char (&code)[5])
{
    return (uint32_t(uint8_t(code[0])) << 24) | (uint32_t(uint8_t(code[1])) << 16) |
           (uint32_t(uint8_t(code[2])) << 8) | uint32_t(uint8_t(code[3]));
}

constexpr uint32_t hardResetCommand = fourCharacterCode("HRST");

typedef struct {
    IUNKNOWN_C_GUTS;
    uint16_t reserved20;
    uint16_t reserved22;
    IOReturn (*Read)(void *, uint64_t chip, uint8_t address, void *buffer, uint64_t capacity,
                     uint32_t flags, uint64_t *length);
    IOReturn (*Write)(void *, uint64_t chip, uint8_t address, const void *buffer, uint64_t length,
                      uint32_t flags);
    IOReturn (*Command)(void *, uint64_t chip, uint32_t command, uint32_t flags);
} PortControllerInterface;

CFUUIDRef portControllerPluginType()
{
    return CFUUIDGetConstantUUIDWithBytes(kCFAllocatorDefault, 0x12, 0xA1, 0xDC, 0xCF, 0xCF, 0x7A,
                                          0x47, 0x75, 0xBE, 0xE5, 0x9C, 0x43, 0x19, 0xF4, 0xCD,
                                          0x2B);
}

CFUUIDRef portControllerInterfaceType()
{
    return CFUUIDGetConstantUUIDWithBytes(kCFAllocatorDefault, 0xC1, 0x3A, 0xCD, 0xD9, 0x20, 0x9E,
                                          0x4B, 0x01, 0xB7, 0xBE, 0xE0, 0x5C, 0xD8, 0x83, 0xC7,
                                          0xB1);
}

void logLine(int32_t registryId, const char *message)
{
    char timestamp[32];
    time_t now = time(nullptr);
    strftime(timestamp, sizeof timestamp, "%Y-%m-%d %H:%M:%S", localtime(&now));
    printf("%s port controller %d: %s\n", timestamp, registryId, message);
    fflush(stdout);
}

int32_t registryIdOf(io_service_t service)
{
    int32_t registryId = -1;
    CFTypeRef value =
        IORegistryEntryCreateCFProperty(service, CFSTR("RID"), kCFAllocatorDefault, 0);
    if (value && CFGetTypeID(value) == CFNumberGetTypeID())
        CFNumberGetValue((CFNumberRef)value, kCFNumberSInt32Type, &registryId);
    if (value)
        CFRelease(value);
    return registryId;
}

uint64_t readRegister(PortControllerInterface **controller, uint8_t address, uint8_t (&buffer)[64])
{
    uint64_t length = 0;
    if ((*controller)->Read(controller, ownChip, address, buffer, sizeof buffer, 0, &length) !=
        kIOReturnSuccess)
        return 0;
    return length;
}

void logRegister(PortControllerInterface **controller, int32_t registryId, const char *name,
                 uint8_t address)
{
    uint8_t value[64] = {0};
    uint64_t length = readRegister(controller, address, value);
    char line[160];
    int written = snprintf(line, sizeof line, "%s (0x%02x) =", name, address);
    for (uint64_t i = 0; i < length && written + 3 < int(sizeof line); i++)
        written += snprintf(line + written, sizeof line - written, " %02X", value[i]);
    logLine(registryId, line);
}

bool isSinkingWithoutPowerDelivery(PortControllerInterface **controller)
{
    uint8_t status[64] = {0};
    if (readRegister(controller, connectionStatusRegister, status) == 0)
        return false;
    if ((status[0] & connectedAsPowerSink) != connectedAsPowerSink)
        return false;
    if ((status[0] & powerContractMask) == powerDeliveryContract)
        return false;
    uint8_t sourceCapabilities[64] = {0};
    if (readRegister(controller, receivedSourceCapabilitiesRegister, sourceCapabilities) == 0)
        return false;
    return (sourceCapabilities[0] & sourceCapabilityCountMask) == 0;
}

bool sendHardReset(PortControllerInterface **controller)
{
    if ((*controller)->Command(controller, ownChip, hardResetCommand, 0) != kIOReturnSuccess)
        return false;
    uint8_t taskResult[64] = {0};
    return readRegister(controller, taskResultRegister, taskResult) > 0 &&
           (taskResult[0] & taskResultCodeMask) == 0;
}

bool recoverPort(io_service_t service)
{
    int32_t registryId = registryIdOf(service);
    IOCFPlugInInterface **plugin = nullptr;
    SInt32 score = 0;
    if (IOCreatePlugInInterfaceForService(service, portControllerPluginType(),
                                          kIOCFPlugInInterfaceID, &plugin,
                                          &score) != kIOReturnSuccess) {
        logLine(registryId, "cannot open, run as root");
        return false;
    }
    PortControllerInterface **controller = nullptr;
    (*plugin)->QueryInterface(plugin, CFUUIDGetUUIDBytes(portControllerInterfaceType()),
                              (LPVOID *)&controller);
    bool recovered = true;
    if (controller && isSinkingWithoutPowerDelivery(controller)) {
        logLine(registryId, "charger connected without USB Power Delivery, sending hard reset");
        logRegister(controller, registryId, "connection status", connectionStatusRegister);
        logRegister(controller, registryId, "status", statusRegister);
        logRegister(controller, registryId, "power delivery status", powerDeliveryStatusRegister);
        recovered = sendHardReset(controller);
        logLine(registryId, recovered ? "hard reset accepted" : "hard reset failed");
    }
    if (controller)
        (*controller)->Release(controller);
    IODestroyPlugInInterface(plugin);
    return recovered;
}

}

int main()
{
    io_iterator_t services = 0;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleHPM"),
                                     &services) != kIOReturnSuccess)
        return 1;
    bool allRecovered = true;
    io_service_t service;
    while ((service = IOIteratorNext(services))) {
        allRecovered = recoverPort(service) && allRecovered;
        IOObjectRelease(service);
    }
    IOObjectRelease(services);
    return allRecovered ? 0 : 1;
}
