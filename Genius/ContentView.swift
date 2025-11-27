import SwiftUI

struct ContentView: View {
    @StateObject private var chatVM = ChatViewModel()
    @State private var inputText = ""
    @State private var showingSidebar = false
    @State private var showFileImporter = false
    @State private var isLoggedIn = false
    @Environment(\.colorScheme) private var scheme
    
    var body: some View {
        ZStack {
            // Animated Radial Gradient background
            AnimatedDeepGradient()
                .ignoresSafeArea()
                .overlay(Color.black.opacity(0.5).ignoresSafeArea())

            VStack(spacing: 0) {
                if !isLoggedIn {
                    Spacer()
                    GlassCard {
                        VStack(spacing: 24) {
                            Image(systemName: "bolt.shield.fill")
                                .font(.system(size: 48))
                                .foregroundStyle(.white)
                                .shadow(color: .blue, radius: 20)
                            Text("Genius Login")
                                .font(.title).bold()
                                .foregroundStyle(.white)
                            GlassButton(title: "Login", systemImage: "person.fill") {
                                Task {
                                    if await chatVM.loginIfNeeded() {
                                        withAnimation { isLoggedIn = true }
                                    }
                                }
                            }
                        }
                        .padding()
                        .frame(width: 320)
                    }
                    Spacer()
                } else {
                    HStack(spacing: 0) {
                        if showingSidebar {
                            GlassSidebar {
                                VStack(spacing: 24) {
                                    GlassButton(title: "Upload PDF", systemImage: "doc.richtext") {
                                        showFileImporter = true
                                    }
                                    GlassButton(title: "Logout", systemImage: "arrow.backward.square") {
                                        isLoggedIn = false
                                        chatVM.messages.removeAll()
                                    }
                                }
                                .padding(.top, 32)
                                Spacer()
                            }
                            .frame(width: 200)
                            .transition(.move(edge: .leading))
                        }
                        ZStack(alignment: .bottom) {
                            VStack(spacing: 0) {
                                HStack {
                                    Button {
                                        withAnimation { showingSidebar.toggle() }
                                    } label: {
                                        Image(systemName: "sidebar.leading")
                                            .font(.title2)
                                            .foregroundColor(.white.opacity(0.8))
                                            .padding(8)
                                            .background(
                                                GlassView()
                                                    .clipShape(Circle())
                                                    .overlay(
                                                        Circle()
                                                            .stroke(Color.white.opacity(0.2), lineWidth: 0.5)
                                                    )
                                            )
                                    }
                                    Spacer()
                                    Text("Genius AI")
                                        .font(.headline)
                                        .foregroundStyle(LinearGradient(colors: [.blue, .purple], startPoint: .leading, endPoint: .trailing))
                                    Spacer().frame(width: 32)
                                }
                                .padding([.top, .horizontal])

                                ScrollViewReader { scrollProxy in
                                    ScrollView {
                                        VStack(spacing: 18) {
                                            ForEach(chatVM.messages) { msg in
                                                ChatBubble(message: msg, playAction: {
                                                    Task { await chatVM.playAudio(for: msg) }
                                                })
                                                    .id(msg.id)
                                            }
                                        }
                                        .padding(.horizontal)
                                        .padding(.bottom, 48)
                                    }
                                    .onChange(of: chatVM.messages.count) { _ in
                                        if let lastID = chatVM.messages.last?.id {
                                            withAnimation {
                                                scrollProxy.scrollTo(lastID, anchor: .bottom)
                                            }
                                        }
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .padding(.bottom, 44)

                            GlassInputBar(
                                text: $inputText,
                                isRecording: chatVM.isRecording,
                                sendAction: {
                                    let txt = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
                                    guard !txt.isEmpty else { return }
                                    inputText = ""
                                    Task { await chatVM.sendText(txt) }
                                },
                                micAction: {
                                    Task {
                                        if !chatVM.isRecording {
                                            await chatVM.startRecording()
                                        } else {
                                            await chatVM.stopRecordingAndTranscribe()
                                        }
                                    }
                                },
                                plusAction: { showFileImporter = true }
                            )
                            .padding(.horizontal, 20)
                            .padding(.bottom, 10)
                        }
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.pdf]) { result in
            switch result {
            case .success(let url):
                Task { await chatVM.uploadPDF(url) }
            default: break
            }
        }
        .alert(isPresented: .constant(chatVM.error != nil)) {
            Alert(
                title: Text("Error"),
                message: Text(chatVM.error ?? ""),
                dismissButton: .default(Text("OK")) {
                    chatVM.clearError()
                }
            )
        }
    }
}

// MARK: - Animated Background
struct AnimatedDeepGradient: View {
    @State private var animate = false
    var body: some View {
        RadialGradient(
            gradient: Gradient(colors: [Color.purple.opacity(0.8), Color.blue.opacity(0.6), Color.black]),
            center: .center,
            startRadius: animate ? 280 : 200,
            endRadius: animate ? 800 : 600
        )
        .animation(.easeInOut(duration: 6).repeatForever(autoreverses: true), value: animate)
        .onAppear { animate = true }
    }
}

// MARK: - GlassSidebar
struct GlassSidebar<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        GlassView()
            .clipShape(RoundedRectangle(cornerRadius: 0, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 0, style: .continuous).stroke(Color.white.opacity(0.2), lineWidth: 0.5))
            .background(Color.clear)
            .overlay(content)
    }
}

// MARK: - Chat Bubble
struct ChatBubble: View {
    let message: Message
    var playAction: () -> Void

    var isUser: Bool { message.role == .user }
    var body: some View {
        HStack {
            if isUser { Spacer() }
            if !isUser {
                GlassCard(cornerRadius: 20) {
                    HStack {
                        Text(message.content)
                            .foregroundStyle(.white)
                            .padding(6)
                        if let url = message.audioURL {
                            Button(action: playAction) {
                                Image(systemName: "speaker.wave.2.fill")
                                    .foregroundColor(.blue)
                            }
                            .padding(.trailing, 6)
                        }
                    }
                }
                .frame(maxWidth: 300, alignment: .leading)
                .shadow(color: .black.opacity(0.2), radius: 8, x: 0, y: 2)
            } else {
                Text(message.content)
                    .foregroundStyle(
                        LinearGradient(colors: [Color.blue, Color.purple], startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .padding(12)
                    .background(
                        Capsule()
                            .fill(Color.blue.opacity(0.35))
                    )
                    .frame(maxWidth: 320, alignment: .trailing)
                    .shadow(color: .black.opacity(0.18), radius: 6, x: 0, y: 2)
            }
            if !isUser { Spacer().frame(width: 24) }
        }
        .padding(isUser ? .trailing : .leading)
        .transition(.move(edge: isUser ? .trailing : .leading))
    }
}

// MARK: - Glass Input Bar
struct GlassInputBar: View {
    @Binding var text: String
    let isRecording: Bool
    let sendAction: () -> Void
    let micAction: () -> Void
    let plusAction: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: plusAction) {
                Image(systemName: "plus")
                    .font(.title3)
                    .foregroundColor(.white)
                    .padding(8)
                    .background(GlassView().clipShape(Circle()))
                    .overlay(Circle().stroke(Color.white.opacity(0.2), lineWidth: 0.5))
            }
            ZStack(alignment: .leading) {
                if text.isEmpty {
                    Text("Message…")
                        .foregroundStyle(.white.opacity(0.36))
                        .padding(.leading, 10)
                }
                TextField("Message…", text: $text, axis: .vertical)
                    .foregroundStyle(.white)
                    .padding(8)
                    .background(Color.clear)
            }
            .frame(minHeight: 36)
            Button(action: micAction) {
                Image(systemName: isRecording ? "mic.fill" : "mic")
                    .font(.title2)
                    .foregroundColor(isRecording ? .red : .white)
                    .shadow(color: isRecording ? .red : .clear, radius: 8)
                    .padding(8)
                    .background(GlassView().clipShape(Circle()))
                    .overlay(Circle().stroke(Color.white.opacity(0.2), lineWidth: 0.5))
            }
            Button(action: sendAction) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title2)
                    .foregroundColor(.white)
                    .shadow(color: .blue.opacity(0.5), radius: 6)
            }
        }
        .padding(10)
        .background(
            GlassView()
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(Color.white.opacity(0.2), lineWidth: 0.5)
                )
        )
        .padding(.bottom, 4)
    }
}
