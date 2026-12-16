import SwiftUI
import UIKit
import UniformTypeIdentifiers

private enum RemoteKeyboardPalette {
    static let background = Color(uiColor: MobileTheme.adaptive(.systemGray4, 0x232427))
    static let characterKey = Color(uiColor: MobileTheme.adaptive(.white, 0x43464B))
    static let specialKey = Color(uiColor: MobileTheme.adaptive(.systemGray2, 0x303236))
    static let pressedKey = Color(uiColor: MobileTheme.adaptive(.systemGray3, 0x263C63))
    static let activeKey = Color(uiColor: MobileTheme.adaptive(.white, 0x263C63))
    static let activeText = Color(uiColor: MobileTheme.adaptive(.black, 0xECEDEF))
    static let keyText = MobileTheme.ink
    static let keyShadow = Color.black.opacity(0.3)
}

private enum RemoteKeyboardMetrics {
    static let keySpacing: CGFloat = 5
    static let rowSpacing: CGFloat = 6
    static let cornerRadius: CGFloat = 7
    static let panelPadding: CGFloat = 6
}

private enum RemoteKeyboardMode: String {
    case system
    case computer
    case shortcuts
}

private extension EnvironmentValues {
    var hasVerticalSystemBar: Bool {
        // The vertical bar environment value ships with the iOS 27.1 SDK.
        #if canImport(SwiftUI, _version: 8.0.85)
        if #available(iOS 27.1, *) { return toolbarVerticalEdge != nil }
        #endif
        return false
    }
}

private struct SessionWindowReader: UIViewRepresentable {
    @Binding var fillsDisplay: Bool

    final class ReaderView: UIView {
        var report: ((Bool) -> Void)?
        private var lastValue: Bool?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard let window, let screen = window.windowScene?.screen else { return }
            // A large multitasking window can also have regular width. Compare
            // all four edges on the window's own display, allowing half a pixel.
            let display = screen.fixedCoordinateSpace
            let frame = window.convert(window.bounds, to: display)
            let bounds = display.bounds
            let tolerance = 0.5 / screen.scale
            let fillsDisplay = !frame.isEmpty &&
                abs(frame.minX - bounds.minX) <= tolerance &&
                abs(frame.minY - bounds.minY) <= tolerance &&
                abs(frame.maxX - bounds.maxX) <= tolerance &&
                abs(frame.maxY - bounds.maxY) <= tolerance
            guard fillsDisplay != lastValue else { return }
            lastValue = fillsDisplay
            // Publish only the latest result after SwiftUI finishes layout.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.lastValue == fillsDisplay else { return }
                self.report?(fillsDisplay)
            }
        }
    }

    func makeUIView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: ReaderView, context: Context) {
        view.report = { fillsDisplay = $0 }
    }
}

private struct WindowsUnlockSheet: View {
    @ObservedObject var session: RemoteSessionModel
    @State private var password = ""
    @State private var blank: Bool
    @State private var remember: Bool
    @State private var useDraft: Bool

    init(session: RemoteSessionModel) {
        self.session = session
        _blank = State(initialValue: session.hasBlankWindowsDraft)
        _remember = State(initialValue: session.hasWindowsDraft)
        _useDraft = State(initialValue: session.hasWindowsDraft && !session.hasBlankWindowsDraft)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if session.hasWindowsDraft && !session.hasBlankWindowsDraft {
                        Toggle("确认使用已填写的密码解锁此 Windows 账号", isOn: $useDraft)
                            .onValueChange(of: useDraft) { if $0 { blank = false; password = "" } }
                    }
                    if !useDraft {
                        SecureField("Windows 账号密码", text: $password)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .disabled(blank)
                        if session.windowsAllowsBlank {
                            Toggle("此账号未设置密码", isOn: $blank)
                                .onValueChange(of: blank) { if $0 { password = "" } }
                        }
                    }
                    Toggle("下次直接登录", isOn: $remember)
                } footer: {
                    Text("保存在本机，供解锁此设备上的账号时使用。")
                }
                Section {
                    Button("解锁") {
                        session.submitWindowsUnlock(password: password, blank: blank, remember: remember, useDraft: useDraft)
                    }.disabled(!useDraft && !blank && (password.isEmpty || password.utf8.count > 1024 || password.contains("\0")))
                    Button("在 Windows 登录界面使用 PIN") { session.cancelWindowsUnlock() }
                }
            }
            .navigationTitle("远端 Windows 已锁屏")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { session.cancelWindowsUnlock() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onDisappear { password = "" }
    }
}

struct RemoteSessionView: View {
    @ObservedObject var session: RemoteSessionModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.hasVerticalSystemBar) private var hasVerticalSystemBar
    @StateObject private var mouseInput = RemoteMouseInput()
    @State private var draggedMouseBarCenter: CGPoint?
    @State private var gameActive = false
    @State private var showViewOnlyNotice = false
    @State private var editingGameControls = false
    @State private var surfaceFrame = CGRect.zero
    @State private var controlsFrame = CGRect.zero
    @State private var iPadWindowFillsDisplay = false
    @StateObject private var systemKeyboardContext = RemoteKeyboardInputContext()
    @StateObject private var keyboardGeometry = RemoteKeyboardGeometry()
    @StateObject private var shortcutStore = RemoteShortcutStore()
    @State private var shortcutManagerVisible = false
    @State private var shortcutManagerPlatform = "unknown"
    @State private var previousKeyboardMode: RemoteKeyboardMode = .computer
    @State private var keyboardInputVisible = false
    @State private var keyboardViewport: KeyboardViewport = .keepViewport
    @State private var keyboardMode: RemoteKeyboardMode = .system
    @State private var animateSystemKeyboardPresentation = true
    @State private var waitingForSystemKeyboard = false
    @State private var viewport = RemoteViewportState()
    @State private var videoBottom: CGFloat?
    @State private var privacyControlFrames: [CGRect] = []
    @State private var disconnectConfirmationVisible = false
    @State private var cursorPosition: CGPoint?
    @State private var statusMenuVisible = false
    @State private var skyRelayCompact = false
    private var sessionStatusBackground: some View {
        RoundedRectangle(cornerRadius: 14).fill(.black.opacity(0.55))
    }

    var body: some View {
        let idiom = UIDevice.current.userInterfaceIdiom
        let hideSystemOverlays = idiom == .phone || iPadWindowFillsDisplay
        let videoEdges: Edge.Set = iPadWindowFillsDisplay || hasVerticalSystemBar ? .all : (idiom == .phone ? .bottom : [])
        let lift = keyboardLift
        let mouseLayout = virtualMouseLayout(keyboardLift: lift)
        ZStack {
            Color.black.ignoresSafeArea()
            GeometryReader { proxy in
                ZStack(alignment: .topLeading) {
                    if let videoRect = RemoteVideoGeometry.aspectFitRect(
                        containerSize: proxy.size,
                        videoSize: session.displayGeometrySize
                    ) {
                        ZStack(alignment: .topLeading) {
                            NativeVideoView(
                                frames: session.videoFrames,
                                onFrameSubmitted: session.recordVideoFrameSubmission,
                                pictureInPicture: session.pictureInPicture
                            )

                            if (mouseLayout == nil && (!session.nativeTouchEnabled || gameActive)) || mouseInput.showsHardwareCursor,
                               !gameActive || !session.supportsRelativeMouse, let cursorPosition = session.viewOnly ? session.remoteCursorPosition : cursorPosition,
                               session.hasVideoFrame, session.remoteCursorShape != 1 {
                                RemoteCursorOverlay(
                                    normalizedPosition: cursorPosition,
                                    normalizedVisualOffset:
                                        session.remoteCursorVisualOffset,
                                    contentSize: videoRect.size,
                                    viewportScale: viewport.scale,
                                    bitmap: session.remoteCursorBitmap,
                                    shape: session.remoteCursorShape
                                )
                                .allowsHitTesting(false)
                            }
                        }
                            .frame(width: videoRect.width,
                                   height: videoRect.height)
                            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { videoBottom = $0 }
                            .position(x: videoRect.midX, y: videoRect.midY)
                            .scaleEffect(viewport.scale, anchor: .center)
                            .offset(x: viewport.offset.width + (mouseLayout?.pan.width ?? 0),
                                    y: viewport.offset.height + (mouseLayout?.pan.height ?? 0) - lift)
                    }

                    RemoteTouchInputView(
                        mouseInput: mouseInput,
                        keyboardGeometry: keyboardInputVisible ? keyboardGeometry : nil,
                        keyboardLift: lift,
                        fittedKeyboardPanLimit: fittedKeyboardPanLimit,
                        keyboardViewportChanged: keyboardInputVisible ? { keyboardViewport = $0 } : nil,
                        hardwareInputEnabled: !session.viewOnly && session.isConnected && session.hasVideoFrame && scenePhase == .active
                            && !gameActive && !statusMenuVisible && !disconnectConfirmationVisible
                            && !shortcutManagerVisible && !session.privacyScreen.unlockNotice
                            && !session.windowsUnlockPrompt && session.windowsUnlockNotice == nil
                            && session.remoteUpdateMessage == nil,
                        captureKeyboard: !keyboardInputVisible || keyboardMode != .system,
                        swapCtrlAndCommand: session.canSwapCtrlAndCommand && session.preferences.swapCtrlAndCommand,
                        sendKey: session.sendKeyState,
                        keyboardInputContext: systemKeyboardContext,
                        videoSize: session.displayGeometrySize,
                        viewOnly: session.viewOnly,
                        nativeTouch: session.nativeTouchEnabled && scenePhase == .active,
                        nativePen: session.supportsNativePen,
                        pencilDoubleTap: {
                            if let shortcut = shortcutStore.pencilDoubleTap { session.sendShortcut(shortcut) }
                        },
                        sendTouch: { session.bridge.sendTouch(contacts: $0, display: session.selectedDisplay) },
                        fixedPicture: session.preferences.fixedPicture,
                        virtualMousePan: mouseLayout?.pan,
                        fixedHotspot: mouseLayout?.fixedHotspotOnSurface,
                        controlMode: session.preferences.mouseControlMode,
                        remoteCursorPosition: session.remoteCursorPosition,
                        remoteCursorPositionRevision: session.remoteCursorPositionRevision,
                        viewport: viewport,
                        viewportChanged: { viewport = $0 },
                        move: { x, y in
                            mouseInput.position(x: x, y: y)
                            cursorPosition = CGPoint(x: CGFloat(x), y: CGFloat(y))
                            session.bridge.sendPointer(x: x, y: y, action: .move)
                        },
                        leftDown: { x, y in
                            mouseInput.position(x: x, y: y)
                            mouseInput.setGestureLeft(true)
                        },
                        leftUp: { x, y in
                            mouseInput.position(x: x, y: y)
                            mouseInput.setGestureLeft(false)
                        },
                        rightClick: { x, y in
                            mouseInput.position(x: x, y: y)
                            mouseInput.clickRight()
                        },
                        scroll: { x, y, dx, dy in
                            mouseInput.position(x: x, y: y)
                            cursorPosition = CGPoint(x: CGFloat(x), y: CGFloat(y))
                            session.sendScroll(x: x, y: y, deltaX: dx, deltaY: dy)
                        }
                    )
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .allowsHitTesting(!gameActive && session.hasVideoFrame)

                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
                .onAppear { surfaceFrame = proxy.frame(in: .global) }
                .onValueChange(of: proxy.frame(in: .global)) { surfaceFrame = $0 }
            }
            // Remote pointer coordinates are measured from the left edge of the video.
            .environment(\.layoutDirection, .leftToRight)
            // Video and touch share the same bounds. Floating controls stay in the safe area.
            .ignoresSafeArea(.container, edges: videoEdges)
            .ignoresSafeArea(.keyboard)
            .onValueChange(of: mouseBarFollowsPointer ? mouseLayout?.pan : nil) { pan in
                guard let pan else {
                    if viewport.freelyPanned { viewport = RemoteViewportState(scale: viewport.scale) }
                    return
                }
                // Retain the edge pan so reversing direction moves the mouse immediately.
                guard abs(pan.width) > 0.001 || abs(pan.height) > 0.001 else { return }
                if keyboardInputVisible { keyboardViewport = .keepViewport }
                viewport = RemoteViewportState(scale: viewport.scale,
                    offset: CGSize(width: viewport.offset.width + pan.width,
                                   height: viewport.offset.height + pan.height - lift), freelyPanned: true)
            }
            .onValueChange(of: surfaceFrame.width > surfaceFrame.height && viewport.scale == 1) { landscapeAtFit in
                if landscapeAtFit && fixedMousePointer {
                    mouseInput.virtualPointer = nil
                    viewport = RemoteViewportState()
                }
            }
            .transaction { transaction in
                transaction.animation = nil
                transaction.disablesAnimations = true
            }

            if !session.hasVideoFrame {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(.white)
                    Text(session.videoStatus)
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.white)
                }
                .padding(20)
                .background(sessionStatusBackground)
                .allowsHitTesting(true)
            }

            if keyboardInputVisible {
                ZStack {
                    if keyboardMode == .system {
                        RemoteSystemKeyboard(session: session,
                            inputContext: systemKeyboardContext,
                            geometry: keyboardGeometry,
                            animatePresentation: animateSystemKeyboardPresentation,
                            didPresent: { waitingForSystemKeyboard = false },
                            shortcuts: shortcutStore.pinned(platform: session.remotePlatform.rawValue),
                            sendShortcut: session.sendShortcut,
                            showShortcuts: { previousKeyboardMode = .shortcuts; keyboardMode = .shortcuts },
                            switchKeyboard: { keyboardMode = .computer },
                            dismiss: { keyboardInputVisible = false })
                    }
                    if keyboardMode != .system || waitingForSystemKeyboard {
                        dockedKeyboard
                    }
                }
                .zIndex(20)
            }

            floatingStatusControls(mouseLayout: mouseLayout)
                .zIndex(30)

            if session.isConnected && session.privacyScreen.unlockNotice {
                privacyUnlockOverlay.zIndex(60)
            }
            if disconnectConfirmationVisible {
                disconnectConfirmationOverlay
                    .zIndex(50)
            }
        }
        .background {
            if idiom == .pad {
                SessionWindowReader(fillsDisplay: $iPadWindowFillsDisplay)
            }
        }
        .overlay(alignment: .top) {
            if showViewOnlyNotice && session.viewOnly {
                Text("当前处于仅观看模式")
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20).padding(.vertical, 12)
                    .background(sessionStatusBackground)
                    .padding(.horizontal, 16).padding(.top, 64)
                    .allowsHitTesting(false)
            }
        }
        .task(id: session.isConnected) {
            showViewOnlyNotice = session.isConnected && session.viewOnly
            guard showViewOnlyNotice else { return }
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if !Task.isCancelled { showViewOnlyNotice = false }
        }
        .onValueChange(of: session.viewOnly) { if !$0 { showViewOnlyNotice = false } }
        .onPreferenceChange(PrivacyControlFrames.self) { privacyControlFrames = $0 }
        .statusBarHidden(hideSystemOverlays || hasVerticalSystemBar)
        .persistentSystemOverlays(hideSystemOverlays ? .hidden : .automatic)
        .sheet(isPresented: Binding(
            get: { session.windowsUnlockPrompt },
            set: { if !$0 && session.windowsUnlockPrompt { session.cancelWindowsUnlock() } }
        )) { WindowsUnlockSheet(session: session) }
        .onValueChange(of: session.windowsUnlockPrompt) { visible in
            if visible {
                gameActive = false
                mouseInput.releaseAll()
                keyboardInputVisible = false
                shortcutManagerVisible = false
            }
        }
        .alert(NSLocalizedString("解锁", comment: ""), isPresented: Binding(
            get: { session.windowsUnlockNotice != nil },
            set: { if !$0 { session.windowsUnlockNotice = nil } }
        )) {
            Button("确认", role: .cancel) { session.windowsUnlockNotice = nil }
        } message: { Text(session.windowsUnlockNotice ?? "") }
        .alert(NSLocalizedString("升级提示", comment: ""), isPresented: Binding(
            get: { !session.privacyScreen.unlockNotice && !session.windowsUnlockPrompt && session.windowsUnlockNotice == nil && session.remoteUpdateMessage != nil },
            set: { if !$0 && !session.privacyScreen.unlockNotice { session.dismissRemoteUpdate() } }
        )) {
            Button(NSLocalizedString("知道了", comment: ""), role: .cancel) { session.dismissRemoteUpdate() }
        } message: {
            Text(session.remoteUpdateMessage ?? "")
        }
        .onValueChange(of: session.privacyScreen.unlockNotice) { visible in
            if visible {
                gameActive = false
                mouseInput.releaseAll()
                keyboardInputVisible = false
                shortcutManagerVisible = false
            }
        }
        .onAppear {
            gameActive = !session.viewOnly && session.preferences.gameMode && !session.privacyScreen.unlockNotice && !session.windowsUnlockPrompt
            mouseInput.send = { x, y, flag, wheel in
                cursorPosition = CGPoint(x: CGFloat(x), y: CGFloat(y))
                if flag == 1 || flag == 3 || flag == 5 { systemKeyboardContext.remoteFocusWillChange() }
                switch flag {
                case 0: session.bridge.sendPointer(x: x, y: y, action: .move)
                case 1: session.bridge.sendPointer(x: x, y: y, action: .leftDown)
                case 2: session.bridge.sendPointer(x: x, y: y, action: .leftUp)
                case 3: session.bridge.sendPointer(x: x, y: y, action: .rightDown)
                case 4: session.bridge.sendPointer(x: x, y: y, action: .rightUp)
                case 5: session.bridge.sendPointer(x: x, y: y, action: .middleDown)
                case 6: session.bridge.sendPointer(x: x, y: y, action: .middleUp)
                case 7: session.sendScroll(x: x, y: y, deltaX: 0, deltaY: wheel)
                default: break
                }
            }
            if let point = session.remoteCursorPosition {
                mouseInput.position(x: Float(point.x), y: Float(point.y))
            }
        }
        .onDisappear {
            editingGameControls = false
            mouseInput.releaseAll()
            mouseInput.send = nil
            mouseInput.lastPrimaryInput = nil
            keyboardInputVisible = false
            viewport = RemoteViewportState()
            cursorPosition = nil
            statusMenuVisible = false
            gameActive = false
            mouseInput.lastPrimaryInput = nil
            keyboardViewport = .keepViewport
            systemKeyboardContext.remoteFocusWillChange()
            mouseInput.releaseAll()
            if session.preferences.fixedMousePointer { mouseInput.virtualPointer = nil }
            mouseInput.position(x: 0.5, y: 0.5)
            cursorPosition = nil
            viewport = RemoteViewportState()
        }
        .onValueChange(of: session.nativeTouchEnabled) { _ in
            mouseInput.showsHardwareCursor = false
        }
        .onValueChange(of: fixedMousePointer) { pinned in
            mouseInput.releaseAll()
            if pinned { mouseInput.virtualPointer = nil }
            if !pinned && viewport.freelyPanned { viewport = RemoteViewportState(scale: viewport.scale) }
        }
        .onValueChange(of: gameActive) { active in
            if !active { editingGameControls = false }
            mouseInput.showsHardwareCursor = false
        }
        .onValueChange(of: session.preferences.mouseControlMode) { _ in
            mouseInput.releaseAll()
            cursorPosition = session.remoteCursorPosition
            if let point = cursorPosition {
                mouseInput.position(x: Float(point.x), y: Float(point.y))
            }
        }
        .onValueChange(of: scenePhase) { phase in
            if phase != .active { mouseInput.releaseAll() }
            if phase == .background { keyboardInputVisible = false }
        }
        .onValueChange(of: keyboardInputVisible) { visible in
            keyboardViewport = visible ? .followInput(mouseInput.lastPrimaryInput) : .keepViewport
            if !visible {
                animateSystemKeyboardPresentation = true
                waitingForSystemKeyboard = false
            }
        }
        .onValueChange(of: session.isConnected) { connected in
            if !connected {
                gameActive = false
                mouseInput.releaseAll()
                if session.preferences.fixedMousePointer { mouseInput.virtualPointer = nil }
                keyboardInputVisible = false
                shortcutManagerVisible = false
            }
        }
        .onValueChange(of: session.remoteCursorPositionRevision) { _ in
            guard !mouseInput.hasVirtualButton, mouseInput.hardwareButtons == 0,
                  mouseInput.touchSurface?.fingerControlsPointer != true, let position = session.remoteCursorPosition else { return }
            mouseInput.position(x: Float(position.x), y: Float(position.y))
            cursorPosition = position
        }
        .fullScreenCover(isPresented: $shortcutManagerVisible, onDismiss: {
            if session.isConnected && scenePhase == .active && !session.privacyScreen.unlockNotice {
                keyboardMode = .shortcuts
                keyboardInputVisible = true
            }
        }) {
            RemoteShortcutManager(store: shortcutStore, platform: shortcutManagerPlatform)
        }
    }

    private var privacyUnlockOverlay: some View {
        ZStack {
            Color.black.opacity(0.28).ignoresSafeArea().contentShape(Rectangle()).onTapGesture { }
            VStack(spacing: 0) {
                VStack(spacing: 12) {
                    Text(NSLocalizedString("隐私屏已被解锁", comment: "")).font(.headline)
                    Text(NSLocalizedString("被控端已通过组合键解除隐私屏。点击“锁定”将重新开启隐私屏，并禁止本机使用组合键解锁。", comment: ""))
                        .font(.subheadline).foregroundStyle(MobileTheme.secondary)
                    let feedback = session.privacyScreen.feedback(at: session.privacyClock)
                    if !feedback.isEmpty { Text(feedback).font(.caption).foregroundStyle(MobileTheme.secondary) }
                }.padding(24)
                Divider()
                HStack(spacing: 0) {
                    Button(NSLocalizedString("确认", comment: "")) { session.privacyScreen.unlockNotice = false }
                        .frame(maxWidth: .infinity, minHeight: 48)
                    Divider().frame(height: 48)
                    Button(NSLocalizedString("锁定", comment: "")) { session.lockPrivacyScreen() }
                        .fontWeight(.semibold).frame(maxWidth: .infinity, minHeight: 48)
                        .disabled(session.viewOnly || !session.privacyScreen.canLock(at: session.privacyClock))
                }
            }
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.2), radius: 18, y: 7)
            .frame(maxWidth: 380).padding(20)
        }
        .accessibilityAddTraits(.isModal)
    }

    private var disconnectMessage: LocalizedStringKey {
        if session.disconnectLockRequest != 0 { return "正在请求锁屏…" }
        if session.disconnectLockFailed { return "锁屏未成功，请手动锁屏后再断开连接。" }
        if session.lockOnDisconnect == true { return "所有控制端断开后锁屏" }
        if session.lockOnDisconnect == false && !session.viewOnly && session.otherControllersConnected {
            return "其他控制端正在使用此设备"
        }
        return "断开后将返回首页"
    }

    private func disconnectRow(_ label: LocalizedStringKey, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(.body.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 48)
                .padding(.horizontal, 16)
                .contentShape(Rectangle())
        }
        .tint(color)
    }

    private var disconnectOptions: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Text("断开远程连接？").font(.headline)
                Text(disconnectMessage).font(.subheadline)
                    .foregroundStyle(MobileTheme.secondary)
            }
            .multilineTextAlignment(.center)
            .padding(18)
            Divider()
            disconnectRow("断开连接", color: MobileTheme.error) {
                disconnectConfirmationVisible = false
                session.disconnect()
            }
            Divider()
            disconnectRow("取消", color: MobileTheme.accent) { disconnectConfirmationVisible = false }
        }
        .disabled(session.disconnectLockRequest != 0)
    }

    private var disconnectConfirmationOverlay: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.opacity(0.28).ignoresSafeArea()
                    .onTapGesture {
                        if session.disconnectLockRequest == 0 { disconnectConfirmationVisible = false }
                    }
                ViewThatFits(in: .vertical) {
                    disconnectOptions.fixedSize(horizontal: false, vertical: true)
                    ScrollView { disconnectOptions }
                }
                .frame(width: min(320, proxy.size.width - 32))
                .background(Color(uiColor: MobileTheme.document))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: .black.opacity(0.2), radius: 18, y: 7)
                .padding(.vertical, 8)
                .accessibilityAddTraits(.isModal)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private func floatingStatusControls(mouseLayout: VirtualMouseLayout?) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: keyboardInputVisible ? .top : .bottom) {
                if session.isConnected && !session.visiblePrivacyWarning.isEmpty {
                    privacyBanner(in: proxy)
                }
                if session.isConnected && !session.privacyScreen.unlockNotice && !disconnectConfirmationVisible {
                    skyRelayControls(narrow: proxy.size.width < 316)
                        .padding(.horizontal, 6).padding(.vertical, 4)
                        .background(.black.opacity(0.88), in: Capsule())
                        .reportPrivacyControlFrame()
                        .padding(.vertical, 8)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height,
                   alignment: keyboardInputVisible ? .top : .bottom)
            .onAppear { controlsFrame = proxy.frame(in: .global) }
            .onValueChange(of: proxy.frame(in: .global)) { controlsFrame = $0 }
            .onValueChange(of: proxy.size) { _ in mouseInput.releaseAll() }
        }
    }

    private func changePointerMode() {
        mouseInput.releaseAll()
        session.editSessionPreferences {
            $0.mouseControlMode = $0.mouseControlMode == .relative ? .absolute : .relative
        }
    }

    private func toggleKeyboard() {
        mouseInput.releaseAll()
        if !keyboardInputVisible { keyboardMode = .system }
        keyboardInputVisible.toggle()
    }

    private func skyRelayControls(narrow: Bool) -> some View {
        let live = session.microphoneSharing
        let pending = session.microphoneRequest != 0
        let mode = session.preferences.mouseControlMode == .relative ? "Touch" : "Trackpad"
        return HStack(spacing: 0) {
            if !session.viewOnly && !skyRelayCompact {
                if !narrow {
                    Button(action: changePointerMode) { Text(mode).frame(width: 74, height: 46) }
                        .accessibilityLabel("Switch to " + mode)
                }
                Button(action: toggleKeyboard) {
                    Image(systemName: keyboardInputVisible ? "keyboard.chevron.compact.down" : "keyboard")
                        .font(.title3).frame(width: 60, height: 46)
                }.accessibilityLabel(keyboardInputVisible ? "Hide keyboard" : "Show keyboard")
            }
            if session.viewOnly && !skyRelayCompact && !narrow {
                Text("View only").padding(.horizontal, 10)
            }
            Button(action: session.toggleMicrophone) {
                Text(live ? "Mic live" : pending ? "Cancel" : "Mic off").frame(width: 76, height: 46)
                    .background(live ? Color.red : .clear, in: Capsule())
            }.accessibilityLabel(live ? "Stop sharing microphone" : pending ? "Cancel microphone" : "Share microphone")
            Button { mouseInput.releaseAll(); statusMenuVisible = true } label: {
                Image(systemName: "ellipsis").font(.title3).frame(width: 52, height: 46)
            }
            .accessibilityLabel("More")
            .confirmationDialog("SkyRelay", isPresented: $statusMenuVisible, titleVisibility: .visible) {
                if pending {
                    Button(live ? "Stop microphone" : "Cancel microphone", action: session.toggleMicrophone)
                }
                if !session.viewOnly {
                    Button("Use " + mode, action: changePointerMode)
                    Button(keyboardInputVisible ? "Hide keyboard" : "Keyboard", action: toggleKeyboard)
                }
                Button(session.audioEnabled ? "Mute Mac audio" : "Play Mac audio", action: session.toggleAudio)
                Button(skyRelayCompact ? "Show controls" : "Hide controls") { skyRelayCompact.toggle() }
                Button("End session", role: .destructive) {
                    keyboardInputVisible = false
                    disconnectConfirmationVisible = true
                }
            }
        }
        .font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
        .buttonStyle(.borderless).tint(.white).foregroundStyle(.white)
    }

    private var viewportVideoRect: CGRect? {
        RemoteVideoGeometry.transformedRect(containerSize: surfaceFrame.size,
            videoSize: session.displayGeometrySize, scale: viewport.scale, offset: viewport.offset)
    }

    private var fittedKeyboardPanLimit: CGFloat {
        guard keyboardInputVisible, viewport.scale == 1, let rect = viewportVideoRect else { return 0 }
        return RemoteVideoGeometry.fittedKeyboardPanLimit(video: rect, coveredFrames: keyboardGeometry.coveredFrames)
    }

    private var keyboardLift: CGFloat {
        guard keyboardInputVisible else { return 0 }
        switch keyboardViewport {
        case .keepViewport: return 0
        case .holdLift(let lift): return lift
        case .panAtFit(let hiddenVideoFraction):
            guard let rect = viewportVideoRect else { return 0 }
            return max(0, fittedKeyboardPanLimit - hiddenVideoFraction * rect.height)
        case .followInput(let anchor):
            // Native touch sends all finger gestures to the host, including three-finger pans.
            guard !session.preferences.fixedPicture || (session.nativeTouchEnabled && keyboardMode == .system),
                  !keyboardGeometry.coveredFrames.isEmpty, let rect = viewportVideoRect else { return 0 }
            // A host app may already have focus before the first tap. At fit scale its
            // bottom row is reachable without jumping to a different part of a zoomed desktop.
            guard anchor != nil || viewport.scale == 1 else { return 0 }
            return RemoteVideoGeometry.keyboardLift(anchor: anchor ?? CGPoint(x: 0.5, y: 1), video: rect,
                surfaceSize: surfaceFrame.size, coveredFrames: keyboardGeometry.coveredFrames)
        }
    }

    private var fixedMousePointer: Bool { !gameActive && session.preferences.fixedMousePointer }
    private var mouseBarFollowsPointer: Bool { gameActive || session.preferences.mouseBarFollowsPointer }

    private func dragMouseGrip(by delta: CGSize) {
        if mouseBarFollowsPointer {
            mouseInput.moveVirtualPointer(by: delta)
            return
        }
        guard !fixedMousePointer, let center = virtualMouseLayout(keyboardLift: keyboardLift)?.center else { return }
        draggedMouseBarCenter = CGPoint(x: center.x + delta.width, y: center.y + delta.height)
    }

    private func finishMouseGripDrag(completed: Bool) {
        guard draggedMouseBarCenter != nil else { return }
        defer { draggedMouseBarCenter = nil }
        guard completed, !fixedMousePointer, !mouseBarFollowsPointer,
              let center = virtualMouseLayout(keyboardLift: keyboardLift)?.center else { return }
        session.editSessionPreferences { $0.manualMouseBarCenter = center }
    }

    private func virtualMouseLayout(keyboardLift: CGFloat) -> VirtualMouseLayout? {
        let visible = gameActive ? session.preferences.gameMouseVisible : session.preferences.virtualMouseVisible
        guard !session.viewOnly, visible, session.hasVideoFrame,
              !controlsFrame.isEmpty, let rect = viewportVideoRect
        else { return nil }
        // Controls respect the safe area. The video can extend under the system bars.
        let surface = surfaceFrame.offsetBy(dx: -controlsFrame.minX, dy: -controlsFrame.minY)
        let displayedVideo = rect.offsetBy(dx: 0, dy: -keyboardLift)
        let video = displayedVideo.offsetBy(dx: surface.minX, dy: surface.minY)
        var keyboard: CGRect?
        if keyboardInputVisible && keyboardMode != .system {
            let size = keyboardPanelSize(in: controlsFrame.size)
            let center = keyboardCenter(in: controlsFrame.size, panelSize: size)
            keyboard = CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2,
                              width: size.width, height: size.height)
        } else if keyboardInputVisible && (fixedMousePointer || mouseBarFollowsPointer) {
            keyboard = keyboardGeometry.coveredFrames.reduce(CGRect.null) { $0.union($1) }
                .offsetBy(dx: surface.minX, dy: surface.minY)
        }
        let targetBounds = session.nativeTouchEnabled && !fixedMousePointer && !mouseBarFollowsPointer
            ? RemoteVideoGeometry.visiblePointerBounds(video: displayedVideo,
                                                       surfaceSize: surfaceFrame.size)
            : RemoteMouseInput.desktopBounds
        return VirtualMouseLayout(video: video, surface: surface, controls: controlsFrame.size, keyboard: keyboard,
                                  target: fixedMousePointer ? nil : mouseInput.virtualPointer,
                                  fixedPicture: session.nativeTouchEnabled || !RemoteVideoGeometry.canPanForPointer(
                                      scale: viewport.scale, fixedPicture: session.preferences.fixedPicture),
                                  fixedPointer: fixedMousePointer,
                                  followsPointer: mouseBarFollowsPointer,
                                  manualCenter: draggedMouseBarCenter ?? session.preferences.manualMouseBarCenter,
                                  targetBounds: targetBounds)
    }

    private var dockedKeyboard: some View {
        GeometryReader { proxy in
            let containerSize = CGSize(width: proxy.size.width,
                                       height: proxy.size.height + proxy.safeAreaInsets.bottom)
            let windowSize = CGSize(
                width: proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing,
                height: containerSize.height + proxy.safeAreaInsets.top)
            let panelSize = keyboardPanelSize(in: containerSize,
                                             bottomInset: proxy.safeAreaInsets.bottom,
                                             windowSize: windowSize)
            remoteKeyboardPanel(bottomInset: proxy.safeAreaInsets.bottom)
                .frame(width: panelSize.width, height: panelSize.height)
                .reportPrivacyControlFrame()
                .background(RemoteKeyboardPanelFrame(geometry: keyboardGeometry))
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { _ in
                    keyboardGeometry.refreshCoveredFrames()
                }
                .onDisappear { keyboardGeometry.refreshCoveredFrames() }
                .position(keyboardCenter(in: containerSize, panelSize: panelSize))
                .transaction { transaction in
                    transaction.animation = nil
                }
        }
        .ignoresSafeArea(.keyboard)
    }

    private func returnToSystemKeyboard() {
        previousKeyboardMode = keyboardMode
        animateSystemKeyboardPresentation = false
        waitingForSystemKeyboard = true
        keyboardMode = .system
    }

    private func remoteKeyboardPanel(bottomInset: CGFloat) -> some View {
        Group {
            if keyboardMode == .shortcuts || (waitingForSystemKeyboard && previousKeyboardMode == .shortcuts) {
                RemoteShortcutPanel(store: shortcutStore, session: session,
                    systemKeyboard: returnToSystemKeyboard,
                    dismiss: { keyboardInputVisible = false },
                    manage: {
                        mouseInput.releaseAll()
                        keyboardInputVisible = false
                        statusMenuVisible = false
                        shortcutManagerPlatform = session.remotePlatform.rawValue
                        shortcutManagerVisible = true
                    })
            } else {
                RemoteComputerKeyboard(session: session, inputContext: systemKeyboardContext,
                    switchKeyboard: returnToSystemKeyboard,
                    showShortcuts: { previousKeyboardMode = .shortcuts; keyboardMode = .shortcuts },
                    dismiss: { keyboardInputVisible = false })
            }
        }
        .padding(.bottom, bottomInset)
        .background(RemoteKeyboardPalette.background)
    }

    private func keyboardPanelSize(in containerSize: CGSize,
                                   bottomInset: CGFloat = 0,
                                   windowSize: CGSize? = nil) -> CGSize {
        CGSize(width: min(780, max(0, containerSize.width)),
               height: min(containerSize.height,
                           keyboardGeometry.panelHeight(in: windowSize ?? containerSize,
                                                        bottomInset: bottomInset)))
    }

    private func keyboardCenter(in containerSize: CGSize,
                                panelSize: CGSize) -> CGPoint {
        CGPoint(x: containerSize.width / 2,
                y: containerSize.height - panelSize.height / 2)
    }

    private func privacyBanner(in proxy: GeometryProxy) -> some View {
        let frame = proxy.frame(in: .global)
        let bottom = session.hasVideoFrame ? videoBottom.map { $0 - frame.minY } : nil
        var limit = proxy.size.height
        if keyboardInputVisible && keyboardMode == .system && !waitingForSystemKeyboard {
            // The safe area ends at the system keyboard. Its input bar sits above it.
            limit -= keyboardGeometry.systemInputBar?.intrinsicContentSize.height ?? RemoteKeyboardInputBar.barHeight
        }
        let controls = privacyControlFrames.map { $0.offsetBy(dx: -frame.minX, dy: -frame.minY) }
        let warning = session.visiblePrivacyWarning
        return PrivacyWarningLayout(videoBottom: bottom, limit: limit, controls: controls) {
            HStack(spacing: 0) {
                Image(systemName: "eye").font(.system(size: 18))
                    .foregroundStyle(Color(red: 1, green: 0.77, blue: 0.43)).accessibilityHidden(true)
                Text(warning).font(.subheadline).foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 10).padding(.vertical, 9)
                Button(action: session.dismissPrivacyWarning) {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 48, height: 48).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(NSLocalizedString("知道了", comment: ""))
            }
            .padding(.leading, 14)
            .background {
                RoundedRectangle(cornerRadius: 14).fill(Color(red: 0.14, green: 0.15, blue: 0.17).opacity(0.95))
                    .onTapGesture {} // Consume taps on the banner before they reach the remote desktop.
            }
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.16)).allowsHitTesting(false) }
            .id(warning)
            .onAppear { UIAccessibility.post(notification: .announcement, argument: warning) }
        }
    }

}

private enum RemoteKeyboardKeyStyle {
    case character
    case special
}

private struct RemoteKeyboardKeyCap: View {
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    let title: String?
    let symbol: String?
    let style: RemoteKeyboardKeyStyle
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 17, weight: .regular))
                } else if let title, title.contains("\n") {
                    let legends = title.components(separatedBy: "\n")
                    if verticalSizeClass == .compact {
                        HStack(spacing: 3) {
                            Text(legends[1]).font(.system(size: 17))
                            Text(legends[0]).font(.system(size: 10))
                                .foregroundStyle(MobileTheme.secondary)
                        }
                    } else {
                        VStack(spacing: 0) {
                            Text(legends[0])
                                .font(.system(size: 10))
                                .foregroundStyle(MobileTheme.secondary)
                            Text(legends[1])
                                .font(.system(size: 18))
                        }
                    }
                } else {
                    Text(title ?? "")
                        .font(.system(size: labelFontSize,
                                      weight: .regular))
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .minimumScaleFactor(0.62)
                }
            }
            .foregroundStyle(active ? RemoteKeyboardPalette.activeText : RemoteKeyboardPalette.keyText)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(RemoteKeyboardPressStyle(backgroundColor: backgroundColor))
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var labelFontSize: CGFloat {
        guard let title else { return 14 }
        switch title.count {
        case 0...1: return 20
        case 2...3: return 14
        default: return 14
        }
    }

    private var backgroundColor: Color {
        if active { return RemoteKeyboardPalette.activeKey }
        switch style {
        case .character: return RemoteKeyboardPalette.characterKey
        case .special: return RemoteKeyboardPalette.specialKey
        }
    }
}

/// Allows slight drift past the key edge while tracking the original finger. The SwiftUI
/// button underneath remains the single-press action for accessibility.
private struct RemoteDeleteKeyTouch: UIViewRepresentable {
    let changed: (Bool) -> Void

    final class Surface: UIControl {
        private let trackingSlop: CGFloat = 8
        var changed: ((Bool) -> Void)?
        private var pressed = false

        override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            pressed = true
            backgroundColor = UIColor.label.withAlphaComponent(0.16)
            changed?(true)
            return true
        }

        override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
            let trackingBounds = bounds.insetBy(dx: -trackingSlop, dy: -trackingSlop)
            if trackingBounds.contains(touch.location(in: self)) { return true }
            finishPress()
            return false
        }

        override func endTracking(_ touch: UITouch?, with event: UIEvent?) { finishPress() }
        override func cancelTracking(with event: UIEvent?) { finishPress() }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { finishPress() }
        }

        private func finishPress() {
            guard pressed else { return }
            pressed = false
            backgroundColor = .clear
            changed?(false)
        }
    }

    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.layer.cornerRadius = RemoteKeyboardMetrics.cornerRadius
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: Surface, context: Context) { view.changed = changed }
}

private struct RemoteKeyboardPressStyle: ButtonStyle {
    let backgroundColor: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: RemoteKeyboardMetrics.cornerRadius,
                                 style: .continuous)
                    .fill(configuration.isPressed
                          ? RemoteKeyboardPalette.pressedKey : backgroundColor)
                    .shadow(color: RemoteKeyboardPalette.keyShadow, radius: 0, y: 1)
            }
    }
}

private final class RemoteKeyboardFeedback: ObservableObject {
    private var generator: UIImpactFeedbackGenerator?

    func prepare() {
        if generator == nil { generator = UIImpactFeedbackGenerator(style: .light) }
        generator?.prepare()
    }

    func keyPressed() {
        let generator = generator ?? UIImpactFeedbackGenerator(style: .light)
        self.generator = generator
        generator.impactOccurred(intensity: 1.0)
        // Keep rapid typing responsive without repeatedly allocating generators.
        generator.prepare()
    }

    func stop() {
        generator = nil
    }
}

private enum RemoteComputerKeyAction {
    case stroke(UInt)
    case modifier(UInt)
    case windowsStart
    case switchKeyboard
    case dismiss
}

private struct RemoteComputerKey {
    let title: String?
    let symbol: String?
    let width: CGFloat
    let style: RemoteKeyboardKeyStyle
    let action: RemoteComputerKeyAction

    init(_ title: String,
         _ keyCode: UInt,
         width: CGFloat = 1,
         isModifier: Bool = false,
         style: RemoteKeyboardKeyStyle? = nil) {
        self.title = title
        self.symbol = nil
        self.width = width
        self.style = style ?? (isModifier ? .special : .character)
        self.action = isModifier ? .modifier(keyCode) : .stroke(keyCode)
    }

    init(_ title: String,
         width: CGFloat = 1,
         style: RemoteKeyboardKeyStyle = .special,
         action: RemoteComputerKeyAction) {
        self.title = title
        self.symbol = nil
        self.width = width
        self.style = style
        self.action = action
    }

    init(symbol: String,
         _ keyCode: UInt,
         width: CGFloat = 1,
         isModifier: Bool = false,
         style: RemoteKeyboardKeyStyle? = nil) {
        self.title = nil
        self.symbol = symbol
        self.width = width
        self.style = style ?? (isModifier ? .special : .character)
        self.action = isModifier ? .modifier(keyCode) : .stroke(keyCode)
    }

    init(symbol: String,
         width: CGFloat = 1,
         style: RemoteKeyboardKeyStyle = .special,
         action: RemoteComputerKeyAction) {
        self.title = nil
        self.symbol = symbol
        self.width = width
        self.style = style
        self.action = action
    }

    var accessibilityLabel: String {
        if let title { return title.replacingOccurrences(of: "\n", with: " ") }
        switch symbol {
        case "shift": return "Shift"
        case "delete.left": return NSLocalizedString("退格", comment: "")
        default: return NSLocalizedString("键盘操作", comment: "")
        }
    }

    func character(shift: Bool) -> String? {
        guard case let .stroke(code) = action, let title else { return nil }
        if (0x41...0x5A).contains(code) { return shift ? title : title.lowercased() }
        let labels = title.components(separatedBy: "\n")
        return labels.count == 2 ? labels[shift ? 0 : 1] : nil
    }

    var modifierCode: UInt? {
        if case let .modifier(keyCode) = action { return keyCode }
        return nil
    }
}

private enum RemoteComputerKeyboardPage: String, CaseIterable {
    case input = "字母数字"
    case controls = "符号功能"

    var rows: [[RemoteComputerKey]] {
        let shift = RemoteComputerKey(symbol: "shift", 0x10, isModifier: true)
        let backspace = RemoteComputerKey(symbol: "delete.left", 0x08, style: .special)
        switch self {
        case .input:
            return [
                [.init("!\n1", 0x31), .init("@\n2", 0x32), .init("#\n3", 0x33),
                 .init("$\n4", 0x34), .init("%\n5", 0x35), .init("^\n6", 0x36),
                 .init("&\n7", 0x37), .init("*\n8", 0x38), .init("(\n9", 0x39),
                 .init(")\n0", 0x30)],
                [.init("Q", 0x51), .init("W", 0x57), .init("E", 0x45),
                 .init("R", 0x52), .init("T", 0x54), .init("Y", 0x59),
                 .init("U", 0x55), .init("I", 0x49), .init("O", 0x4F),
                 .init("P", 0x50)],
                [.init("A", 0x41), .init("S", 0x53), .init("D", 0x44),
                 .init("F", 0x46), .init("G", 0x47), .init("H", 0x48),
                 .init("J", 0x4A), .init("K", 0x4B), .init("L", 0x4C)],
                [shift, .init("Z", 0x5A), .init("X", 0x58), .init("C", 0x43),
                 .init("V", 0x56), .init("B", 0x42), .init("N", 0x4E),
                 .init("M", 0x4D), backspace]
            ]
        case .controls:
            return [
                [.init("~\n`", 0xC0), .init("_\n-", 0xBD), .init("+\n=", 0xBB),
                 .init("{\n[", 0xDB), .init("}\n]", 0xDD), .init("|\n\\", 0xDC),
                 .init(":\n;", 0xBA), .init("\"\n'", 0xDE),
                 .init("<\n,", 0xBC), .init(">\n.", 0xBE), .init("?\n/", 0xBF)],
                [.init("F1", 0x70), .init("F2", 0x71), .init("F3", 0x72),
                 .init("F4", 0x73), .init("F5", 0x74), .init("F6", 0x75)],
                [.init("F7", 0x76), .init("F8", 0x77), .init("F9", 0x78),
                 .init("F10", 0x79), .init("F11", 0x7A), .init("F12", 0x7B)],
                [.init("Esc", 0x1B, style: .special), .init("Tab", 0x09, style: .special),
                 .init("Caps", 0x14), .init("Ins", 0x2D), .init("Del", 0x2E),
                 .init("Home", 0x24), .init("End", 0x23)],
                [shift, .init("←", 0x25), .init("↑", 0x26), .init("↓", 0x28),
                 .init("→", 0x27), .init("PgUp", 0x21), .init("PgDn", 0x22), backspace]
            ]
        }
    }

    func rows(compact: Bool) -> [[RemoteComputerKey]] {
        let rows = self.rows
        guard compact, self == .controls else { return rows }
        // Landscape has room for one full function-key row, leaving the same
        // five-row height budget as the input page (including common keys).
        return [rows[0], rows[1] + rows[2], rows[3], rows[4]]
    }
}

private struct RemoteComputerKeyboard: View {
    @ObservedObject var session: RemoteSessionModel
    let inputContext: RemoteKeyboardInputContext
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @State private var deleteRepeat: (code: UInt, task: Task<Void, Never>)?
    @StateObject private var feedback = RemoteKeyboardFeedback()
    let switchKeyboard: () -> Void
    let showShortcuts: () -> Void
    let dismiss: () -> Void
    @State private var activeModifiers: Set<UInt> = []
    @State private var page: RemoteComputerKeyboardPage = .input

    private var commonRow: [RemoteComputerKey] {
        let platform = session.remotePlatform.rawValue
        var keys = [RemoteComputerKey("Ctrl", 0x11, isModifier: true)]
        if session.remotePlatform == .windows {
            keys.append(.init("Win", action: .windowsStart))
            keys.append(.init("Win+", 0x5B, isModifier: true))
        } else {
            keys.append(.init(RemoteShortcut.modifierName(91, platform: platform), 0x5B, isModifier: true))
        }
        return keys + [
            .init(RemoteShortcut.modifierName(18, platform: platform), 0x12, isModifier: true),
            .init(NSLocalizedString("空格", comment: ""), 0x20, width: 2.6),
            .init(NSLocalizedString("回车", comment: ""), 0x0D, width: 1.4, style: .special)
        ]
    }

    var body: some View {
        VStack(spacing: 0) {
            RemoteKeyboardToolbar(
                switchKeyboard: {
                    feedback.keyPressed()
                    releaseModifiers()
                    switchKeyboard()
                },
                more: {
                    releaseModifiers()
                    showShortcuts()
                },
                dismiss: {
                    feedback.keyPressed()
                    releaseModifiers()
                    dismiss()
                },
                dismissAccessibilityLabel: NSLocalizedString("收起电脑键盘", comment: "")
            ) {
                if verticalSizeClass == .compact {
                    pageTabs
                } else {
                    Spacer(minLength: 0)
                }
            }

            if verticalSizeClass != .compact {
                pageTabs
                    .padding(.horizontal, RemoteKeyboardMetrics.panelPadding)
            }

            GeometryReader { proxy in
                // Anchor both bottom rows to the input page's dimensions so
                // shared controls keep their size and position across pages.
                let inputRows = RemoteComputerKeyboardPage.input
                    .rows(compact: verticalSizeClass == .compact)
                let rows = page.rows(compact: verticalSizeClass == .compact)
                let inputRowCount = CGFloat(inputRows.count)
                let sharedRowHeight = max(0, (proxy.size.height -
                    inputRowCount * RemoteKeyboardMetrics.rowSpacing) / (inputRowCount + 1))
                let inputEdgeRow = inputRows.last ?? []
                let edgeKeyWidth = max(0, proxy.size.width -
                    CGFloat(max(0, inputEdgeRow.count - 1)) * RemoteKeyboardMetrics.keySpacing) /
                    max(1, inputEdgeRow.reduce(CGFloat.zero) { $0 + $1.width })

                VStack(spacing: RemoteKeyboardMetrics.rowSpacing) {
                    VStack(spacing: RemoteKeyboardMetrics.rowSpacing) {
                        ForEach(Array(rows.dropLast().enumerated()), id: \.offset) { _, row in
                            RemoteComputerKeyboardRow(
                                keys: row,
                                activeModifiers: activeModifiers,
                                action: handleKey, deleteTouch: handleDeleteTouch
                            )
                        }
                    }
                    .frame(maxHeight: .infinity)

                    if let row = rows.last {
                        RemoteComputerKeyboardRow(
                            keys: row,
                            activeModifiers: activeModifiers,
                            action: handleKey, deleteTouch: handleDeleteTouch,
                            fixedEdgeWidth: edgeKeyWidth
                        )
                        .frame(height: sharedRowHeight)
                    }

                    RemoteComputerKeyboardRow(
                        keys: commonRow,
                        activeModifiers: activeModifiers,
                        action: handleKey, deleteTouch: handleDeleteTouch
                    )
                    .frame(height: sharedRowHeight)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .padding(RemoteKeyboardMetrics.panelPadding)
        }
        .foregroundStyle(RemoteKeyboardPalette.keyText)
        .buttonStyle(.plain)
        .background(RemoteKeyboardPalette.background)
        .onValueChange(of: scenePhase) { if $0 != .active { stopDeleteRepeat() } }
        .onAppear { feedback.prepare() }
        .onDisappear {
            releaseModifiers()
            feedback.stop()
        }
    }

    private var pageTabs: some View {
        HStack(spacing: 6) {
            ForEach(RemoteComputerKeyboardPage.allCases, id: \.self) { item in
                Button {
                    guard page != item else { return }
                    feedback.keyPressed()
                    stopDeleteRepeat()
                    page = item
                } label: {
                    Text(NSLocalizedString(item.rawValue, comment: ""))
                        .font(.system(size: 14, weight: page == item ? .semibold : .regular))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(page == item ? RemoteKeyboardPalette.specialKey : .clear,
                                    in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(String(format: NSLocalizedString("%1$@键盘页", comment: ""), NSLocalizedString(item.rawValue, comment: "")))
                .accessibilityAddTraits(page == item ? .isSelected : [])
            }
        }
        .frame(height: 36)
    }

    private func handleKey(_ key: RemoteComputerKey) {
        feedback.keyPressed()
        switch key.action {
        case .windowsStart:
            activeModifiers.removeAll()
            session.sendKeyStroke(0x5B)
        case let .modifier(keyCode):
            if activeModifiers.contains(keyCode) {
                activeModifiers.remove(keyCode)
            } else {
                activeModifiers.insert(keyCode)
            }
        case let .stroke(keyCode):
            inputContext.remoteFocusWillChange()
            if session.supportsTextInput && !session.preferences.gameMode && activeModifiers.isSubset(of: [0x10]),
               inputContext.physicalKeyboard?.shortcutHeld != true,
               let text = key.character(shift: activeModifiers.contains(0x10)) {
                _ = session.sendSystemTextEdit(deleting: 0, inserting: text)
            } else {
                session.sendKeyChord(keyCode, modifiers: Array(activeModifiers))
            }
            activeModifiers.removeAll()
        case .switchKeyboard:
            releaseModifiers()
            switchKeyboard()
        case .dismiss:
            releaseModifiers()
            dismiss()
        }
    }

    private func handleDeleteTouch(_ code: UInt, _ pressed: Bool) {
        guard pressed else {
            if deleteRepeat?.code == code { stopDeleteRepeat() }
            return
        }
        stopDeleteRepeat()
        let modifiers = Array(activeModifiers)
        activeModifiers.removeAll()
        feedback.keyPressed()
        session.sendKeyChord(code, modifiers: modifiers)
        let task = Task { @MainActor [session] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            while !Task.isCancelled {
                session.sendKeyChord(code, modifiers: modifiers)
                try? await Task.sleep(nanoseconds: 60_000_000)
            }
        }
        deleteRepeat = (code, task)
    }

    private func stopDeleteRepeat() {
        deleteRepeat?.task.cancel()
        deleteRepeat = nil
    }

    private func releaseModifiers() {
        stopDeleteRepeat()
        activeModifiers.removeAll()
    }
}

private struct RemoteComputerKeyboardRow: View {
    let keys: [RemoteComputerKey]
    let activeModifiers: Set<UInt>
    let action: (RemoteComputerKey) -> Void
    let deleteTouch: (UInt, Bool) -> Void
    var fixedEdgeWidth: CGFloat? = nil

    var body: some View {
        GeometryReader { proxy in
            let spacing = RemoteKeyboardMetrics.keySpacing
            let edgeWidth = keys.count > 2 ? fixedEdgeWidth : nil
            let flexibleKeys = edgeWidth == nil ? keys[...] : keys.dropFirst().dropLast()
            let totalWidth = flexibleKeys.reduce(CGFloat.zero) { $0 + $1.width }
            let keySpace = max(0, proxy.size.width -
                               2 * (edgeWidth ?? 0) -
                               CGFloat(max(0, keys.count - 1)) * spacing)
            let unitWidth = keySpace / totalWidth

            HStack(spacing: spacing) {
                ForEach(Array(keys.enumerated()), id: \.offset) { index, key in
                    let width = index == 0 || index == keys.count - 1
                        ? (edgeWidth ?? unitWidth * key.width) : unitWidth * key.width
                    let isActive = key.modifierCode.map(activeModifiers.contains) ?? false
                    let visibleSymbol = isActive && key.symbol == "shift"
                        ? "shift.fill" : key.symbol
                    RemoteKeyboardKeyCap(
                        title: key.title,
                        symbol: visibleSymbol,
                        style: key.style,
                        active: isActive
                    ) {
                        action(key)
                    }
                    .frame(width: width)
                    .overlay {
                        if case let .stroke(code) = key.action, code == 0x08 || code == 0x2E {
                            RemoteDeleteKeyTouch { deleteTouch(code, $0) }
                                .accessibilityHidden(true)
                        }
                    }
                    .accessibilityLabel(key.accessibilityLabel)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        // These rows reproduce the physical PC keyboard layout.
        .environment(\.layoutDirection, .leftToRight)
        .frame(maxHeight: .infinity)
    }
}

private struct PrivacyControlFrames: PreferenceKey {
    static let defaultValue: [CGRect] = []
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

extension View {
    func reportPrivacyControlFrame() -> some View {
        background {
            GeometryReader { proxy in
                Color.clear.preference(key: PrivacyControlFrames.self, value: [proxy.frame(in: .global)])
            }
        }
    }
}

private struct PrivacyWarningLayout: Layout {
    let videoBottom: CGFloat?
    let limit: CGFloat
    let controls: [CGRect]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let banner = subviews.first else { return }
        let gap: CGFloat = 12
        let size = banner.sizeThatFits(ProposedViewSize(width: min(500, max(1, bounds.width - 2 * gap)), height: nil))
        let lowest = min(bounds.height, limit) - size.height - gap
        let y = videoBottom.map { min($0 + gap, lowest) } ?? lowest
        var rect = CGRect(origin: CGPoint(x: (bounds.width - size.width) / 2, y: y), size: size)
        for control in controls.sorted(by: { $0.minY > $1.minY }) where rect.intersects(control) {
            rect.origin.y = control.minY - rect.height - gap
        }
        banner.place(at: CGPoint(x: bounds.midX, y: bounds.minY + max(0, rect.minY)),
                     anchor: .top, proposal: ProposedViewSize(size))
    }
}

private struct RemoteCursorOverlay: View {
    let normalizedPosition: CGPoint
    let normalizedVisualOffset: CGPoint
    let contentSize: CGSize
    let viewportScale: CGFloat
    let bitmap: RemoteCursorBitmap?
    let shape: Int

    var body: some View {
        let scale = max(viewportScale, 0.0001)
        // The bitmap carries its own hotspot. The visual offset corrects only
        // the locally drawn semantic glyph.
        let visualOffset = bitmap == nil ? normalizedVisualOffset : .zero
        let x = min(max(normalizedPosition.x + visualOffset.x, 0), 1) *
            contentSize.width
        let y = min(max(normalizedPosition.y + visualOffset.y, 0), 1) *
            contentSize.height
        let offset = bitmap.map {
            CGPoint(x: $0.image.size.width / 2 - $0.hotspot.x, y: $0.image.size.height / 2 - $0.hotspot.y)
        } ?? RemoteCursorGlyph.hotspotOffset(for: shape)

        ZStack(alignment: .topLeading) {
            Group {
                if let bitmap {
                    bitmap
                } else {
                    RemoteCursorGlyph(shape: shape)
                }
            }
                // The cursor lives inside the exact same transformed view as
                // the decoded frame, so its anchor cannot drift from video
                // because of an independently reconstructed transform. Undo
                // the outer zoom for the glyph itself and pre-divide the
                // hotspot offset so the cursor remains a constant screen size.
                .scaleEffect(1 / scale, anchor: .center)
                .position(x: x + offset.x / scale,
                          y: y + offset.y / scale)
        }
        .frame(width: contentSize.width, height: contentSize.height,
               alignment: .topLeading)
    }
}

extension RemoteCursorBitmap: View {
    var body: some View {
        // Keep the cursor's fractional display scale in the layout. Passing
        // the UIImage to SwiftUI also registers that scale with UIImageAsset.
        if let pixels = image.cgImage {
            Image(decorative: pixels, scale: 1)
                .interpolation(.high)
                .resizable()
                .frame(width: image.size.width, height: image.size.height)
                .accessibilityHidden(true)
        }
    }
}

struct RemoteCursorGlyph: View {
    static let side: CGFloat = 15
    private static let glyphWidth = side * 5 / 6
    let shape: Int

    var body: some View {
        Group {
            if shape == 0 {
                ZStack {
                    RemoteCursorArrowShape()
                        .stroke(Color.black, style: StrokeStyle(lineWidth: Self.side / 10, lineJoin: .round))
                    RemoteCursorArrowShape()
                        .fill(Color.white)
                }
                .frame(width: Self.glyphWidth, height: Self.side)
            } else if shape == 7 {
                ZStack {
                    RemoteIBeamShape()
                        .stroke(Color.black, lineWidth: Self.side / 10)
                    RemoteIBeamShape()
                        .stroke(Color.white, lineWidth: Self.side / 20)
                }
                .frame(width: Self.glyphWidth, height: Self.side)
            } else {
                Image(systemName: availableSymbolName)
                    .font(.system(size: Self.glyphWidth, weight: .black))
                    .symbolRenderingMode(.monochrome)
                    .foregroundStyle(.white)
                    .shadow(color: .black, radius: 0.75)
            }
        }
        .frame(width: Self.side, height: Self.side)
        .accessibilityHidden(true)
    }

    static func hotspotOffset(for shape: Int) -> CGPoint {
        switch shape {
        case 0:
            // Tip of the centered arrow path.
            return CGPoint(x: glyphWidth * (0.5 - 0.08), y: side * (0.5 - 0.04))
        case 3:
            return CGPoint(x: side * 0.3, y: side * 0.3)
        default:
            return .zero
        }
    }

    private var availableSymbolName: String {
        let desired: String
        switch shape {
        case 2: desired = "questionmark.circle.fill"
        case 3: desired = "hand.point.up.left.fill"
        case 4: desired = "arrow.triangle.2.circlepath"
        case 5: desired = "hourglass"
        case 6: desired = "scope"
        case 8: desired = "arrow.turn.up.right"
        case 9: desired = "plus.square.on.square"
        case 10: desired = "arrow.up.and.down.and.arrow.left.and.right"
        case 11, 12: desired = "nosign"
        case 13: desired = "hand.raised.fill"
        case 14: desired = "hand.raised.fist.fill"
        case 15, 25: desired = "arrow.left.and.right"
        case 16, 26: desired = "arrow.up.and.down"
        case 17: desired = "arrow.up"
        case 18: desired = "arrow.right"
        case 19: desired = "arrow.down"
        case 20: desired = "arrow.left"
        case 21: desired = "arrow.up.right"
        case 22: desired = "arrow.up.left"
        case 23: desired = "arrow.down.right"
        case 24: desired = "arrow.down.left"
        case 27: desired = "arrow.up.right.and.arrow.down.left"
        case 28: desired = "arrow.up.left.and.arrow.down.right"
        default: desired = "arrow.up.left"
        }
        return UIImage(systemName: desired) == nil ? "arrow.up.left" : desired
    }
}

struct RemoteCursorArrowShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.08,
                              y: rect.minY + rect.height * 0.04))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.08,
                                 y: rect.minY + rect.height * 0.78))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.34,
                                 y: rect.minY + rect.height * 0.60))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.55,
                                 y: rect.minY + rect.height * 0.94))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.73,
                                 y: rect.minY + rect.height * 0.84))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.52,
                                 y: rect.minY + rect.height * 0.51))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.88,
                                 y: rect.minY + rect.height * 0.49))
        path.closeSubpath()
        return path
    }
}

private struct RemoteIBeamShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let centerX = rect.midX
        let top = rect.minY + 2
        let bottom = rect.maxY - 2
        path.move(to: CGPoint(x: centerX, y: top))
        path.addLine(to: CGPoint(x: centerX, y: bottom))
        path.move(to: CGPoint(x: rect.minX + 5, y: top))
        path.addLine(to: CGPoint(x: rect.maxX - 5, y: top))
        path.move(to: CGPoint(x: rect.minX + 5, y: bottom))
        path.addLine(to: CGPoint(x: rect.maxX - 5, y: bottom))
        return path
    }
}
