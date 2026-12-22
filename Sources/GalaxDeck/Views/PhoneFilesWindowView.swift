import QuickLook
import SwiftUI
import UniformTypeIdentifiers

struct PhoneFilesWindowView: View {
    @Bindable var viewModel: BridgeViewModel
    @State private var searchText = ""
    @State private var isGridView = false
    @State private var selectedItem: RemoteFileItem?
    @State private var previewImage: NSImage?
    @State private var previewFileURL: URL?
    @State private var isLoadingPreview = false
    @State private var isDropTargeted = false
    @State private var showNewFolderPrompt = false
    @State private var newFolderName = ""
    @State private var showRenamePrompt = false
    @State private var renameText = ""
    @State private var quickLookURL: URL?

    private let sidebarLocations: [(name: String, icon: String, path: String)] = [
        ("Downloads", "arrow.down.circle", "/sdcard/Download"),
        ("Camera", "camera", "/sdcard/DCIM/Camera"),
        ("Screenshots", "photo.on.rectangle", "/sdcard/DCIM/Screenshots"),
        ("Pictures", "photo.stack", "/sdcard/Pictures"),
        ("Documents", "doc.text", "/sdcard/Documents"),
        ("Movies", "film", "/sdcard/Movies"),
        ("Internal Storage", "internaldrive", "/sdcard")
    ]

    private var filteredFiles: [RemoteFileItem] {
        guard !searchText.trimmingCharacters(in: .whitespaces).isEmpty else {
            return viewModel.remoteFiles
        }
        return viewModel.remoteFiles.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationSplitView {
            List(sidebarLocations, id: \.path, selection: Binding(
                get: { viewModel.currentRemotePath },
                set: { newPath in
                    if let newPath {
                        selectedItem = nil
                        previewImage = nil
                        Task { await viewModel.loadRemoteFiles(path: newPath) }
                    }
                }
            )) { loc in
                Label(loc.name, systemImage: loc.icon)
                    .tag(loc.path)
            }
            .navigationSplitViewColumnWidth(min: 165, ideal: 185, max: 220)
        } detail: {
            HSplitView {
                fileBrowserPane
                    .frame(minWidth: 360)
                inspectorPane
                    .frame(minWidth: 210, idealWidth: 240, maxWidth: 290)
            }
        }
        .frame(minWidth: 760, minHeight: 480)
        .quickLookPreview($quickLookURL)
        .onKeyPress(.space) {
            if let item = selectedItem, !item.isDirectory {
                triggerQuickLook(item)
                return .handled
            }
            return .ignored
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
        }
        .task {
            if viewModel.activeSerial != nil {
                await viewModel.loadRemoteFiles(path: viewModel.currentRemotePath)
            }
        }
    }

    private var fileBrowserPane: some View {
        VStack(spacing: 0) {
            toolbarHeader
            Divider()
            if viewModel.activeSerial == nil {
                ContentUnavailableView(
                    "Phone Not Connected",
                    systemImage: "wifi.slash",
                    description: Text("Connect your Samsung Galaxy in GalaxDeck to browse and transfer files.")
                )
            } else if viewModel.isLoadingFiles {
                Spacer()
                ProgressView("Loading \(viewModel.currentRemotePath)...")
                Spacer()
            } else if filteredFiles.isEmpty {
                ContentUnavailableView(
                    "Folder is Empty",
                    systemImage: "folder",
                    description: Text("Drag and drop files here to upload to \(viewModel.currentRemotePath)")
                )
            } else if isGridView {
                gridContent
            } else {
                listContent
            }
            if let feedback = viewModel.actionFeedback {
                Divider()
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.caption)
                    Text(feedback)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.thinMaterial)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.accentColor, lineWidth: isDropTargeted ? 3 : 0)
                .padding(4)
        )
    }

    private var toolbarHeader: some View {
        HStack(spacing: 8) {
            Button {
                let parent = URL(fileURLWithPath: viewModel.currentRemotePath).deletingLastPathComponent().path
                let target = parent.hasPrefix("/sdcard") ? parent : "/sdcard"
                selectedItem = nil
                previewImage = nil
                Task { await viewModel.loadRemoteFiles(path: target) }
            } label: {
                Image(systemName: "chevron.left")
            }
            .disabled(viewModel.currentRemotePath == "/sdcard")
            .help("Up one folder")

            Text(viewModel.currentRemotePath)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.head)

            Spacer()

            TextField("Filter", text: $searchText)
                .textFieldStyle(.roundedBorder)
                .frame(width: 130)
                .controlSize(.small)

            Picker("View", selection: $isGridView) {
                Image(systemName: "list.bullet").tag(false)
                Image(systemName: "square.grid.2x2").tag(true)
            }
            .pickerStyle(.segmented)
            .frame(width: 68)
            .controlSize(.small)

            Button {
                viewModel.mountInFinder()
            } label: {
                Label("Finder", systemImage: "externaldrive.connected.to.line.below")
            }
            .controlSize(.small)
            .disabled(viewModel.activeSerial == nil)
            .help("Mount Samsung Galaxy in Finder sidebar (WebDAV)")

            Button {
                newFolderName = ""
                showNewFolderPrompt = true
            } label: {
                Image(systemName: "folder.badge.plus")
            }
            .controlSize(.small)
            .disabled(viewModel.activeSerial == nil)
            .help("New Folder")

            Button {
                viewModel.pickAndSendFiles(remoteDir: viewModel.currentRemotePath)
            } label: {
                Label("Upload", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .disabled(viewModel.activeSerial == nil)

            Button {
                Task { await viewModel.loadRemoteFiles(path: viewModel.currentRemotePath) }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .controlSize(.small)
        }
        .padding(10)
        .alert("New Folder", isPresented: $showNewFolderPrompt) {
            TextField("Folder name", text: $newFolderName)
            Button("Create") {
                let name = newFolderName
                Task { await viewModel.createRemoteFolder(named: name) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Rename Item", isPresented: $showRenamePrompt) {
            TextField("New name", text: $renameText)
            Button("Rename") {
                if let item = selectedItem {
                    let target = renameText
                    Task { await viewModel.renameRemoteItem(item, to: target) }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var listContent: some View {
        List(filteredFiles, selection: $selectedItem) { item in
            HStack(spacing: 8) {
                Image(systemName: iconName(for: item))
                    .foregroundStyle(item.isDirectory ? .blue : .secondary)
                    .frame(width: 18)
                Text(item.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Text(item.formattedSize)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            .tag(item)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                openItem(item)
            }
            .onTapGesture(count: 1) {
                selectItem(item)
            }
        }
        .listStyle(.inset)
    }

    private var gridContent: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 12)], spacing: 12) {
                ForEach(filteredFiles) { item in
                    VStack(spacing: 6) {
                        if !item.isDirectory && isImageFile(item.name) {
                            GridThumbnailView(item: item, viewModel: viewModel)
                                .frame(width: 64, height: 48)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        } else {
                            Image(systemName: iconName(for: item))
                                .font(.system(size: 30))
                                .foregroundStyle(item.isDirectory ? .blue : .secondary)
                                .frame(height: 48)
                        }
                        Text(item.name)
                            .font(.caption2)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity)
                    .background(
                        selectedItem == item ? Color.accentColor.opacity(0.18) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 8)
                    )
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        openItem(item)
                    }
                    .onTapGesture(count: 1) {
                        selectItem(item)
                    }
                }
            }
            .padding(12)
        }
    }

    private var inspectorPane: some View {
        VStack(spacing: 12) {
            if let item = selectedItem {
                if isLoadingPreview {
                    ProgressView("Loading preview...")
                        .frame(maxHeight: 180)
                } else if let previewImage {
                    Image(nsImage: previewImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxHeight: 190)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .onDrag {
                            if let previewFileURL {
                                return NSItemProvider(object: previewFileURL as NSURL)
                            }
                            return NSItemProvider()
                        }
                } else {
                    Image(systemName: iconName(for: item))
                        .font(.system(size: 48))
                        .foregroundStyle(item.isDirectory ? .blue : .secondary)
                        .padding(.top, 24)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(3)
                    Text(item.formattedSize)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Spacer()

                VStack(spacing: 8) {
                    if !item.isDirectory {
                        Button {
                            Task { await viewModel.downloadRemoteFile(item) }
                        } label: {
                            Label("Save to Downloads", systemImage: "arrow.down.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)

                        Button {
                            triggerQuickLook(item)
                        } label: {
                            Label("QuickLook (Space)", systemImage: "eye")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    } else {
                        Button {
                            openItem(item)
                        } label: {
                            Label("Open Folder", systemImage: "folder")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }

                    Button {
                        if let item = selectedItem {
                            renameText = item.name
                            showRenamePrompt = true
                        }
                    } label: {
                        Label("Rename", systemImage: "pencil")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button(role: .destructive) {
                        Task {
                            await viewModel.deleteRemoteFile(item)
                            selectedItem = nil
                            previewImage = nil
                        }
                    } label: {
                        Label("Delete from Phone", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            } else {
                Spacer()
                Text("Select a file to preview, download, or drag to Mac")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Spacer()
            }
        }
        .padding(14)
        .background(.background)
    }

    private func selectItem(_ item: RemoteFileItem) {
        selectedItem = item
        previewImage = nil
        previewFileURL = nil
        guard !item.isDirectory, isImageFile(item.name) else { return }

        isLoadingPreview = true
        Task {
            let cached = await viewModel.cachePreviewFile(item)
            await MainActor.run {
                isLoadingPreview = false
                if selectedItem == item, let cached {
                    previewFileURL = cached
                    previewImage = NSImage(contentsOf: cached)
                }
            }
        }
    }

    private func openItem(_ item: RemoteFileItem) {
        if item.isDirectory {
            selectedItem = nil
            previewImage = nil
            Task { await viewModel.loadRemoteFiles(path: item.fullPath) }
        } else {
            Task { await viewModel.downloadRemoteFile(item) }
        }
    }

    private func iconName(for item: RemoteFileItem) -> String {
        if item.isDirectory { return "folder.fill" }
        let ext = URL(fileURLWithPath: item.name).pathExtension.lowercased()
        switch ext {
        case "jpg", "jpeg", "png", "webp", "gif", "heic": return "photo"
        case "mp4", "mov", "mkv", "webm": return "film"
        case "mp3", "m4a", "wav", "flac": return "music.note"
        case "pdf": return "doc.richtext"
        case "zip", "rar", "7z", "tar", "gz": return "doc.zipper"
        case "apk": return "shippingbox"
        default: return "doc"
        }
    }

    private func isImageFile(_ name: String) -> Bool {
        let ext = URL(fileURLWithPath: name).pathExtension.lowercased()
        return ["jpg", "jpeg", "png", "webp", "gif", "heic"].contains(ext)
    }

    private func triggerQuickLook(_ item: RemoteFileItem) {
        if let previewFileURL, selectedItem == item {
            quickLookURL = previewFileURL
            return
        }
        Task {
            if let cached = await viewModel.cachePreviewFile(item) {
                await MainActor.run {
                    quickLookURL = cached
                }
            }
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard !providers.isEmpty else { return false }
        for provider in providers {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                guard let data = item as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) else {
                    return
                }
                Task { @MainActor in
                    await viewModel.sendFiles([url], remoteDir: viewModel.currentRemotePath)
                }
            }
        }
        return true
    }
}

private struct GridThumbnailView: View {
    let item: RemoteFileItem
    let viewModel: BridgeViewModel
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "photo")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
        }
        .task(id: item.fullPath) {
            if let url = await viewModel.cachePreviewFile(item) {
                image = NSImage(contentsOf: url)
            }
        }
    }
}
