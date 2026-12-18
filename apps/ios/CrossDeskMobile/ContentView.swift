import AVFoundation
import SwiftUI
import UIKit

enum MobileLayout {
    static let twoColumnBreakpoint: CGFloat = 900
    static let homeMaximumWidth: CGFloat = 1200
    static let readableMaximumWidth: CGFloat = 720
}

extension View {
    // Keep change callbacks available on iOS 16 without using the deprecated
    // overload on newer systems. Neither branch fires on initial appearance.
    @ViewBuilder
    func onValueChange<Value: Equatable>(of value: Value,
                                         perform action: @escaping (Value) -> Void) -> some View {
        if #available(iOS 17.0, *) {
            onChange(of: value) { _, newValue in action(newValue) }
        } else {
            onChange(of: value, perform: action)
        }
    }

    func readableContentWidth() -> some View {
        frame(maxWidth: MobileLayout.readableMaximumWidth)
            .frame(maxWidth: .infinity)
    }
}

enum HomeDestination: Hashable {
    case settings
    case announcements
    case announcement(AnnouncementSelection)
}

struct ContentView: View {
    @AppStorage(ThemeMode.preference) private var themeMode = ThemeMode.system
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var session: RemoteSessionModel

    var body: some View {
        Group {
            if session.sessionVisible {
                RemoteSessionView(session: session)
                    .transition(.opacity)
            } else {
                RelayHome(session: session)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: session.sessionVisible)
        .environmentObject(session.appUpdates)
        .tint(MobileTheme.accent)
        .sheet(isPresented: Binding(
            get: { session.privacyNoticeVisible },
            set: { if !$0 { session.dismissPrivacyNotice() } }
        )) {
            PrivacyConsentView(session: session)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
                .interactiveDismissDisabled()
        }
        .alert("SkyDrive", isPresented: Binding(
            get: { session.connectionFailureMessage != nil || !session.relayIssue.isEmpty },
            set: { if !$0 { session.dismissConnectionFailure(); session.relayIssue = "" } }
        )) {
            if AVAudioSession.sharedInstance().recordPermission == .denied && session.sessionVisible {
                Button("Open Settings") { openAppSettings() }
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text(session.connectionFailureMessage ?? session.relayIssue)
        }
        .preferredColorScheme(themeMode.scheme)
        .onAppear {
            if !session.sessionVisible {
                AppOrientation.endSession()
            }
            if scenePhase == .active {
                session.applicationDidBecomeActive()
            }
        }
        .onValueChange(of: scenePhase) { phase in
            if phase == .active {
                session.applicationDidBecomeActive()
            } else if phase == .background {
                session.applicationDidEnterBackground()
            }
        }
    }
}

private func openAppSettings() {
    if let url = URL(string: UIApplication.openSettingsURLString) {
        UIApplication.shared.open(url)
    }
}

private struct RelayHome: View {
    @ObservedObject var session: RemoteSessionModel
    @Environment(\.scenePhase) private var phase
    @AppStorage("skyrelay.skipMic") private var skipped = false
    @State private var mic = AVAudioSession.sharedInstance().recordPermission
    @State private var saved: SkyDrivePair?
    @State private var savedUnavailable = false
    @State private var scanned: SkyDrivePair?
    @State private var scanning = false
    @State private var confirming = false
    @State private var forgetting = false
    @State private var settings = false
    @State private var error = ""
    @State private var cameraBlocked = false
    @State private var requesting = false
    private var needsMic: Bool { mic != .granted && !skipped }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    HStack {
                        Image("RelayMark").resizable().scaledToFit().frame(width: 32)
                        Text("SkyDrive").font(.title2.bold())
                        Spacer()
                        Button { settings = true } label: {
                            Image(systemName: "gearshape").frame(width: 44, height: 44)
                        }.accessibilityLabel("Settings")
                        .disabled(session.isConnecting)
                    }
                    Group {
                        if session.isConnecting {
                            ProgressView().controlSize(.large)
                            title("Connecting to " + session.connectingName,
                                  saved == nil ? "Choose Pair phone on your Mac. Your mic is off." : "Verifying your Mac. Your mic is off.")
                            Button("Cancel", role: .cancel) { session.disconnect() }
                        } else if !session.hasNetworkConsent {
                            symbol("lock.shield")
                            title("Connect to your Mac", "Review how SkyDrive uses the network before pairing.")
                            primary("Review privacy notice", action: session.showPrivacyNotice)
                        } else if savedUnavailable {
                            symbol("lock")
                            title("Saved Mac unavailable", "Unlock your device and try again. Your pairing hasn’t been cleared.")
                            primary("Try again", action: refresh)
                        } else if needsMic && saved == nil {
                            symbol("mic.slash")
                            title("Set up your microphone",
                                  "Allow microphone access now and finish the driver setup on your Mac. Start muted. Tap Unmute to use this phone as your Mac’s microphone.")
                            primary(mic == .denied ? "Open microphone settings" : "Allow microphone", action: requestMic)
                            Button("Skip for now") { skipped = true }.frame(minHeight: 44)
                        } else {
                            symbol(saved == nil ? "qrcode.viewfinder" : "desktopcomputer")
                            title(saved?.name ?? "Connect to your Mac",
                                  saved == nil ? "Scan once, then choose Pair phone on your Mac for one-tap access." : "Paired · Keep SkyDrive open on your Mac. Your mic starts off.")
                            if let saved {
                                primary("Connect") { session.pairMac(saved) }
                            } else {
                                primary("Scan Mac QR", action: scan)
                            }
                            if mic != .granted {
                                Button("Set up microphone", action: requestMic).frame(minHeight: 44)
                            } else {
                                Label("Microphone ready · Off", systemImage: "mic.slash")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }.disabled(requesting)
                    if !error.isEmpty {
                        Text(error).foregroundStyle(.red).accessibilityLabel(error)
                        if cameraBlocked { Button("Open Settings", action: openAppSettings) }
                    }
                }
                .padding(24).frame(maxWidth: 480).frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
            }
            .background(LinearGradient(colors: [Color.blue.opacity(0.10), Color(uiColor: .systemBackground)],
                                       startPoint: .top, endPoint: .center).ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $settings) { preferences }
        }
        .onAppear { refresh() }
        .onValueChange(of: phase) { if $0 == .active { refresh() } }
        .fullScreenCover(isPresented: $scanning, onDismiss: { confirming = scanned != nil }) {
            ZStack {
                Color.black.ignoresSafeArea()
                QRReader { value in
                    guard scanning else { return }
                    scanned = value.flatMap { SkyDrivePair(scan: $0) }
                    if scanned == nil {
                        error = value == nil ? "Camera unavailable. Close other camera apps and try again." :
                            "Invalid or expired code. Scan the current code in SkyDrive."
                    }
                    scanning = false
                }
                VStack {
                    Text("Scan your Mac’s code").font(.headline).padding().background(.black.opacity(0.72), in: Capsule())
                    Spacer()
                    Image(systemName: "viewfinder").font(.system(size: 208, weight: .ultraLight))
                        .accessibilityHidden(true).allowsHitTesting(false)
                    Spacer()
                    Button("Cancel") { scanning = false }.buttonStyle(.borderedProminent).controlSize(.large)
                }.padding().foregroundStyle(.white)
            }
        }
        .alert("Connect to " + (scanned?.name ?? "Mac") + "?", isPresented: $confirming) {
            Button("Cancel", role: .cancel) { scanned = nil }
            Button("Connect") {
                if let scanned { session.pairMac(scanned) }
                scanned = nil
            }
        } message: { Text("Only scan your own Mac. Choose Pair phone on the Mac to save access. Your mic stays off.") }
    }

    private var preferences: some View {
        List {
            Section("Permissions") {
                Button(mic == .granted ? "Microphone ready · Open Settings" : "Set up microphone") {
                    if mic == .granted { openAppSettings() } else { requestMic() }
                }
                Button("Camera settings", action: openAppSettings)
            }
            if saved != nil || savedUnavailable {
                Section("Saved Mac") {
                    Button("Forget " + (saved?.name ?? "saved Mac"), role: .destructive) { forgetting = true }
                }
            }
            Section {
                NavigationLink("Privacy policy") { PrivacyPolicyView() }
                NavigationLink("About and licenses") { ThirdPartyLicensesView(session: session) }
                if session.hasNetworkConsent {
                    Button("Withdraw network consent", role: .destructive) {
                        session.revokeNetworkConsent()
                        settings = false
                    }
                }
            }
        }
        .toolbar(.visible, for: .navigationBar)
        .navigationTitle("SkyDrive")
        .alert("Forget this Mac?", isPresented: $forgetting) {
            Button("Cancel", role: .cancel) {}
            Button("Forget", role: .destructive) {
                if ConnectionCredentialStore.removePassword(for: RemoteSessionModel.pairedAccount) {
                    saved = nil
                    savedUnavailable = false
                } else { error = "Could not remove the saved Mac. Try again." }
                settings = false
            }
        } message: { Text("This clears the saved connection on this device. On the Mac, choose Settings → Paired phone → Unpair before pairing again.") }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 46, weight: .medium)).foregroundStyle(.blue)
            .frame(width: 112, height: 112).background(.blue.opacity(0.1), in: Circle())
            .padding(.top, 26).accessibilityHidden(true)
    }
    private func title(_ heading: String, _ body: String) -> some View {
        VStack(spacing: 12) {
            Text(heading).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Text(body).foregroundStyle(.secondary)
        }
    }
    private func primary(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(label).fontWeight(.semibold).frame(maxWidth: .infinity, minHeight: 28) }
            .buttonStyle(.borderedProminent).controlSize(.large)
    }
    private func refresh() {
        mic = AVAudioSession.sharedInstance().recordPermission
        if mic == .granted { skipped = false }
        if AVCaptureDevice.authorizationStatus(for: .video) == .authorized && cameraBlocked {
            cameraBlocked = false
            error = ""
        }
        do {
            let record = try ConnectionCredentialStore.password(for: RemoteSessionModel.pairedAccount)
            saved = record.flatMap(SkyDrivePair.init(record:))
            savedUnavailable = record != nil && saved == nil
        } catch {
            saved = nil
            savedUnavailable = true
        }
    }
    private func requestMic() {
        guard mic == .undetermined else { openAppSettings(); return }
        requesting = true
        AVAudioSession.sharedInstance().requestRecordPermission { _ in
            DispatchQueue.main.async { requesting = false; refresh() }
        }
    }
    private func scan() {
        guard !needsMic, session.hasNetworkConsent else { return }
        error = ""
        scanned = nil
        requesting = true
        AVCaptureDevice.requestAccess(for: .video) { allowed in
            DispatchQueue.main.async {
                requesting = false
                cameraBlocked = !allowed
                if allowed { scanning = true }
                else { error = "Allow Camera in Settings to scan your Mac." }
            }
        }
    }
}

/// AVFoundation decodes QR metadata locally. No still images or video are saved.
private struct QRReader: UIViewControllerRepresentable {
    let completion: (String?) -> Void
    func makeUIViewController(context: Context) -> Reader {
        let reader = Reader()
        reader.completion = completion
        return reader
    }
    func updateUIViewController(_ controller: Reader, context: Context) {}
    static func dismantleUIViewController(_ controller: Reader, coordinator: ()) { controller.stop() }

    final class Reader: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
        var completion: ((String?) -> Void)?
        private let capture = AVCaptureSession()
        private let queue = DispatchQueue(label: "skydrive.qr")
        private lazy var preview = AVCaptureVideoPreviewLayer(session: capture)
        override func viewDidLoad() {
            super.viewDidLoad()
            preview.videoGravity = .resizeAspectFill
            view.layer.addSublayer(preview)
            let output = AVCaptureMetadataOutput()
            guard let device = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device),
                  capture.canAddInput(input) else { fail(); return }
            capture.addInput(input)
            guard capture.canAddOutput(output) else { fail(); return }
            capture.addOutput(output)
            guard output.availableMetadataObjectTypes.contains(.qr) else { fail(); return }
            output.setMetadataObjectsDelegate(self, queue: .main)
            output.metadataObjectTypes = [.qr]
            queue.async { [capture] in capture.startRunning() }
        }
        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            preview.frame = view.bounds
            if let orientation = view.window?.windowScene?.interfaceOrientation,
               let video = AVCaptureVideoOrientation(rawValue: orientation.rawValue),
               preview.connection?.isVideoOrientationSupported == true {
                preview.connection?.videoOrientation = video
            }
        }
        private func fail() { DispatchQueue.main.async { [weak self] in self?.completion?(nil) } }
        func stop() {
            completion = nil
            queue.async { [capture] in capture.stopRunning() }
        }
        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject],
                            from connection: AVCaptureConnection) {
            guard let code = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue else { return }
            completion?(code)
            stop()
        }
    }
}
