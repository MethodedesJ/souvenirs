import AVFoundation

/// Le son du montage : PCM 16 bits stéréo à 44,1 kHz, écrit en AAC.
enum Son {
    static let cadence = 44100

    static let pcm: [String: Any] = [
        AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: cadence, AVNumberOfChannelsKey: 2,
        AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
    ]
    static let aac: [String: Any] = [
        AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: cadence, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 160_000,
    ]

    /// `echantillons` alterne gauche et droite. `position` est le numéro du premier échantillon dans la vidéo.
    static func tampon(_ echantillons: ArraySlice<Int16>, a position: Int) throws -> CMSampleBuffer {
        var description = AudioStreamBasicDescription(
            mSampleRate: Double(cadence), mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 2, mBitsPerChannel: 16, mReserved: 0)
        var format: CMAudioFormatDescription?
        try verifier(CMAudioFormatDescriptionCreate(
            allocator: nil, asbd: &description, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil,
            extensions: nil, formatDescriptionOut: &format))

        var bloc: CMBlockBuffer?
        let octets = echantillons.count * 2
        try verifier(CMBlockBufferCreateWithMemoryBlock(
            allocator: nil, memoryBlock: nil, blockLength: octets, blockAllocator: nil, customBlockSource: nil,
            offsetToData: 0, dataLength: octets, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &bloc))
        try echantillons.withUnsafeBytes {
            try verifier(CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: bloc!, offsetIntoDestination: 0, dataLength: octets))
        }

        var tampon: CMSampleBuffer?
        try verifier(CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: nil, dataBuffer: bloc!, formatDescription: format!, sampleCount: echantillons.count / 2,
            presentationTimeStamp: CMTime(value: CMTimeValue(position), timescale: CMTimeScale(cadence)),
            packetDescriptions: nil, sampleBufferOut: &tampon))
        return tampon!
    }

    private static func verifier(_ statut: OSStatus) throws {
        guard statut == noErr else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(statut)) }
    }
}
