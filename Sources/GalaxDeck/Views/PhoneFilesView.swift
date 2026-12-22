import SwiftUI

struct PhoneFilesView: View {
    @Bindable var viewModel: BridgeViewModel

    private let shortcuts: [(label: String, path: String)] = [
        ("Downloads", "/sdcard/Download"),
        ("Camera", "/sdcard/DCIM/Camera"),
        ("Screenshots", "/sdcard/DCIM/Screenshots"),
        ("Documents", "/sdcard/Documents")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("Phone Files")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                if viewModel.currentRemotePath != "/sdcard" {
                    Button {
                        let parent = URL(fileURLWithPath: viewModel.currentRemotePath).deletingLastPathComponent().path
                        let target = parent.hasPrefix("/sdcard") ? parent : "/sdcard"
                        Task { await viewModel.loadRemoteFiles(path: target) }
                    } label: {
                        Image(systemName: "chevron.up")
                            .font(.caption2)
                    }
                    .buttonStyle(.borderless)
                    .help("Go up one folder")
                }

                Button {
                    Task { await viewModel.loadRemoteFiles(path: viewModel.currentRemotePath) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption2)
                }
                .buttonStyle(.borderless)
                .help("Refresh folder")
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(shortcuts, id: \.path) { item in
                        Button(item.label) {
                            Task { await viewModel.loadRemoteFiles(path: item.path) }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .tint(viewModel.currentRemotePath == item.path ? .accentColor : .secondary)
                    }
                }
            }

            Text(viewModel.currentRemotePath)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.head)

            if viewModel.isLoadingFiles {
                HStack {
                    Spacer()
                    ProgressView()
                        .controlSize(.small)
                    Spacer()
                }
                .frame(height: 120)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        if viewModel.remoteFiles.isEmpty {
                            Text("Empty folder (drop files here to upload)")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .padding(8)
                        } else {
                            ForEach(viewModel.remoteFiles) { item in
                                fileRow(item)
                            }
                        }
                    }
                    .padding(4)
                }
                .frame(height: 140)
                .background(Color(nsColor: .textBackgroundColor).opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(.quaternary, lineWidth: 1)
        )
        .task {
            await viewModel.loadRemoteFiles(path: viewModel.currentRemotePath)
        }
    }

    private func fileRow(_ item: RemoteFileItem) -> some View {
        HStack(spacing: 6) {
            Image(systemName: item.isDirectory ? "folder.fill" : "doc")
                .font(.caption2)
                .foregroundStyle(item.isDirectory ? .blue : .secondary)
                .frame(width: 14)

            Text(item.name)
                .font(.caption2)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer()

            Text(item.formattedSize)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.tertiary)

            if !item.isDirectory {
                Button {
                    Task { await viewModel.downloadRemoteFile(item) }
                } label: {
                    Image(systemName: "arrow.down.circle")
                        .font(.caption2)
                }
                .buttonStyle(.borderless)
                .help("Download to Mac ~/Downloads")
            }

            Button {
                Task { await viewModel.deleteRemoteFile(item) }
            } label: {
                Image(systemName: "trash")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help("Delete from phone")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            if item.isDirectory {
                Task { await viewModel.loadRemoteFiles(path: item.fullPath) }
            } else {
                Task { await viewModel.downloadRemoteFile(item) }
            }
        }
    }
}
