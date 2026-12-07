import { Buffer } from 'node:buffer';
import { DynamicLibrary, getUint64 } from 'node:ffi';

const ownChip = 0n;
const taskResultRegister = 0x09;
const statusRegister = 0x1a;
const receivedSourceCapabilitiesRegister = 0x30;
const connectionStatusRegister = 0x3f;
const powerDeliveryStatusRegister = 0x40;
const connectedAsPowerSink = 0x03;
const powerContractMask = 0x0c;
const powerDeliveryContract = 0x0c;
const sourceCapabilityCountMask = 0x07;
const taskResultCodeMask = 0x0f;
const utf8Encoding = 0x08000100;
const signedInt32NumberType = 3;
const portControllerPluginType = '12A1DCCF-CF7A-4775-BEE5-9C4319F4CD2B';
const plugInInterfaceType = 'C244E858-109C-11D4-91D4-0050E4C6426F';
const portControllerInterfaceType = 'C13ACDD9-209E-4B01-B7BE-E05CD883C7B1';
const vtableSlot = { queryInterface: 1, release: 3, read: 5, command: 7 };

const coreFoundation = new DynamicLibrary(
    '/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation'
);
const ioKit = new DynamicLibrary('/System/Library/Frameworks/IOKit.framework/IOKit');

const createString = coreFoundation.getFunction('CFStringCreateWithCString', {
    return: 'pointer',
    arguments: ['pointer', 'string', 'uint32']
});
const createUuid = coreFoundation.getFunction('CFUUIDCreateFromString', {
    return: 'pointer',
    arguments: ['pointer', 'pointer']
});
const readNumber = coreFoundation.getFunction('CFNumberGetValue', {
    return: 'bool',
    arguments: ['pointer', 'int32', 'buffer']
});
const releaseObject = coreFoundation.getFunction('CFRelease', {
    arguments: ['pointer']
});
const serviceMatching = ioKit.getFunction('IOServiceMatching', {
    return: 'pointer',
    arguments: ['string']
});
const matchingServices = ioKit.getFunction('IOServiceGetMatchingServices', {
    return: 'int32',
    arguments: ['uint32', 'pointer', 'buffer']
});
const nextService = ioKit.getFunction('IOIteratorNext', {
    return: 'uint32',
    arguments: ['uint32']
});
const releaseService = ioKit.getFunction('IOObjectRelease', {
    return: 'int32',
    arguments: ['uint32']
});
const registryProperty = ioKit.getFunction('IORegistryEntryCreateCFProperty', {
    return: 'pointer',
    arguments: ['uint32', 'pointer', 'pointer', 'uint32']
});
const createPlugIn = ioKit.getFunction('IOCreatePlugInInterfaceForService', {
    return: 'int32',
    arguments: ['uint32', 'pointer', 'pointer', 'buffer', 'buffer']
});
const destroyPlugIn = ioKit.getFunction('IODestroyPlugInInterface', {
    return: 'int32',
    arguments: ['pointer']
});

type PortController = {
    registryId: number;
    read: (address: number) => Buffer;
    command: (code: string) => number;
};

function uuid(text: string): bigint {
    return createUuid(null, createString(null, text, utf8Encoding));
}

function uuidRegisterHalves(text: string): [bigint, bigint] {
    const bytes = Buffer.from(text.replaceAll('-', ''), 'hex');
    return [bytes.readBigUInt64LE(0), bytes.readBigUInt64LE(8)];
}

function fourCharacterCode(code: string): number {
    return Buffer.from(code, 'latin1').readUInt32BE(0);
}

function method(object: bigint, slot: number, signature: object) {
    return ioKit.toFunction(getUint64(getUint64(object, 0), slot * 8), signature);
}

function logLine(registryId: number, message: string): void {
    const timestamp = new Date().toLocaleString('sv-SE');
    console.log(`${timestamp} port controller ${registryId}: ${message}`);
}

function registryIdOf(service: number): number {
    const key = createString(null, 'RID', utf8Encoding);
    const value = registryProperty(service, key, null, 0);
    releaseObject(key);
    if (value === 0n) return -1;
    const registryId = Buffer.alloc(4);
    readNumber(value, signedInt32NumberType, registryId);
    releaseObject(value);
    return registryId.readInt32LE(0);
}

function openPortController(service: number): [PortController, () => void] | string {
    const plugInSlot = Buffer.alloc(8);
    const score = Buffer.alloc(4);
    const created = createPlugIn(
        service,
        uuid(portControllerPluginType),
        uuid(plugInInterfaceType),
        plugInSlot,
        score
    );
    if (created !== 0) return `cannot open (0x${(created >>> 0).toString(16)}), run as root`;
    const plugIn = plugInSlot.readBigUInt64LE(0);
    const controllerSlot = Buffer.alloc(8);
    const [interfaceLow, interfaceHigh] = uuidRegisterHalves(portControllerInterfaceType);
    method(plugIn, vtableSlot.queryInterface, {
        return: 'int32',
        arguments: ['pointer', 'uint64', 'uint64', 'buffer']
    })(plugIn, interfaceLow, interfaceHigh, controllerSlot);
    const controller = controllerSlot.readBigUInt64LE(0);
    if (controller === 0n) {
        destroyPlugIn(plugIn);
        return 'port controller interface unavailable';
    }
    const readRegister = method(controller, vtableSlot.read, {
        return: 'int32',
        arguments: ['pointer', 'uint64', 'uint8', 'buffer', 'uint64', 'uint32', 'buffer']
    });
    const sendCommand = method(controller, vtableSlot.command, {
        return: 'int32',
        arguments: ['pointer', 'uint64', 'uint32', 'uint32']
    });
    const read = (address: number): Buffer => {
        const value = Buffer.alloc(64);
        const length = Buffer.alloc(8);
        if (readRegister(controller, ownChip, address, value, 64n, 0, length) !== 0)
            return Buffer.alloc(0);
        return value.subarray(0, Number(length.readBigUInt64LE(0)));
    };
    const command = (code: string): number => {
        if (sendCommand(controller, ownChip, fourCharacterCode(code), 0) !== 0) return -1;
        const taskResult = read(taskResultRegister);
        return taskResult.length > 0 ? taskResult[0] & taskResultCodeMask : -1;
    };
    const close = (): void => {
        method(controller, vtableSlot.release, { return: 'uint32', arguments: ['pointer'] })(
            controller
        );
        destroyPlugIn(plugIn);
    };
    return [{ registryId: registryIdOf(service), read, command }, close];
}

function isSinkingWithoutPowerDelivery(controller: PortController): boolean {
    const status = controller.read(connectionStatusRegister);
    if (status.length === 0) return false;
    if ((status[0] & connectedAsPowerSink) !== connectedAsPowerSink) return false;
    if ((status[0] & powerContractMask) === powerDeliveryContract) return false;
    const sourceCapabilities = controller.read(receivedSourceCapabilitiesRegister);
    if (sourceCapabilities.length === 0) return false;
    return (sourceCapabilities[0] & sourceCapabilityCountMask) === 0;
}

function logRegister(controller: PortController, name: string, address: number): void {
    const value = controller.read(address).toString('hex').toUpperCase();
    logLine(controller.registryId, `${name} (0x${address.toString(16)}) = ${value}`);
}

function recoverPort(controller: PortController): boolean {
    if (!isSinkingWithoutPowerDelivery(controller)) return true;
    logLine(
        controller.registryId,
        'charger connected without USB Power Delivery, sending hard reset'
    );
    logRegister(controller, 'connection status', connectionStatusRegister);
    logRegister(controller, 'status', statusRegister);
    logRegister(controller, 'power delivery status', powerDeliveryStatusRegister);
    const accepted = controller.command('HRST') === 0;
    logLine(controller.registryId, accepted ? 'hard reset accepted' : 'hard reset failed');
    return accepted;
}

function recoverAllPorts(): boolean {
    const iterator = Buffer.alloc(4);
    if (matchingServices(0, serviceMatching('AppleHPM'), iterator) !== 0) return false;
    const services = iterator.readUInt32LE(0);
    let allRecovered = true;
    for (let service = nextService(services); service !== 0; service = nextService(services)) {
        const opened = openPortController(service);
        if (typeof opened === 'string') {
            logLine(registryIdOf(service), opened);
            allRecovered = false;
        } else {
            const [controller, close] = opened;
            allRecovered = recoverPort(controller) && allRecovered;
            close();
        }
        releaseService(service);
    }
    releaseService(services);
    return allRecovered;
}

process.exitCode = recoverAllPorts() ? 0 : 1;
