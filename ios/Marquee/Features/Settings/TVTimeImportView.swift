import SwiftUI
import UniformTypeIdentifiers

struct TVTimeImportView: View {
    @Environment(\.marqueeTheme) private var theme
    @State private var importStatus: ImportJob?
    @State private var showImporter = false
    @State private var message: String?
    @State private var busy = false

    var body: some View {
        Form {
            Section {
                Text("Export your data from TV Time (GDPR zip) and Marquee will add what’s in it to your diary. Nothing you’ve logged here changes.")
                    .foregroundStyle(theme.inkMuted)
            }

            Section {
                if let importStatus {
                    LabeledContent("Status") {
                        Text(importStatus.status ?? "unknown")
                            .foregroundStyle(theme.olive)
                    }
                    if let line = importStatus.summary.map({ "\($0.titles) titles in your diary." }) ?? importStatus.errorMessage {
                        Text(line)
                            .font(.caption)
                            .foregroundStyle(theme.inkMuted)
                    }
                } else {
                    Text("No import running.")
                        .foregroundStyle(theme.inkMuted)
                }
            } header: {
                Text("Last job")
            }

            Section {
                Button {
                    showImporter = true
                } label: {
                    Text("Choose GDPR zip")
                }
                .disabled(busy)
                Button {
                    Task { await refresh() }
                } label: {
                    Text("Refresh status")
                }
            }

            if let message {
                Section {
                    Text(message).foregroundStyle(theme.olive)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .marqueeCanvas()
        .navigationTitle("TV Time")
        .task { await refresh() }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.zip],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                Task { await upload(url) }
            case .failure(let error):
                message = error.localizedDescription
            }
        }
    }

    private func refresh() async {
        if let res = try? await DiaryService.importStatus() {
            importStatus = res.job
        }
    }

    private func upload(_ url: URL) async {
        busy = true
        defer { busy = false }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let res = try await DiaryService.uploadTVTime(fileURL: url)
            importStatus = res.job
            message = "Import started."
            Haptics.success()
        } catch {
            message = error.localizedDescription
        }
    }
}

extension UTType {
    static var zip: UTType { UTType(filenameExtension: "zip") ?? .archive }
}
