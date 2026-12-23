import PhotosUI
import SwiftUI

/// You: how you watch, what you love, and the way to the rest.
struct ProfileView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var importing = false
    @State private var stats: DashboardStats? = UITestingFixtures.emptyDiary ? nil : DiaryService.cachedDashboardStats()
    @State private var colours: [String: UInt32] = [:]
    @State private var loading = true
    @State private var failed = false
    @State private var showStats = UITestingFixtures.startTab == "stats"
    @State private var showBadges = UITestingFixtures.startTab == "badges"

    private var entries: [LibraryEntry] { UITestingFixtures.emptyDiary ? [] : LibraryStore.shared.entries }

    var body: some View {
        let model = ProfileModel(stats: stats, entries: entries, colours: colours)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    AvatarButton()
                    Spacer()
                    NavigationLink { SettingsView() } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(theme.ink)
                            .frame(width: 44, height: 44)
                            .background(theme.soft, in: Circle())
                    }
                    .buttonStyle(PressablePosterStyle())
                    .accessibilityLabel("Settings")
                }
                .padding(.top, 8)
                if entries.isEmpty, stats == nil, loading {
                    waiting
                } else if entries.isEmpty, stats == nil, failed {
                    ErrorStateView(message: "Check your connection and try again.") { Task { await load() } }.padding(.horizontal, -20)
                } else {
                    page(model)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
        }
        .scrollsToTop(on: .you)
        .background(theme.ground)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $showStats) { StatsView() }
        .onChange(of: AppRouter.shared.stats, initial: true) {
            guard AppRouter.shared.stats else { return }
            AppRouter.shared.stats = false
            showStats = true
        }
        .navigationDestination(isPresented: $showBadges) { BadgesView(stats: stats) }
        .task { if stats == nil || Freshness.shared.isStale("you") { await load() } else { loading = false } }
        .task(id: entries.count) { await mixColours() }
        .refreshable { await load() }
    }

    @ViewBuilder
    private func page(_ model: ProfileModel) -> some View {
        Text(model.headline)
            .houseText(.title)
            .foregroundStyle(theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, 16)
        if let detail = entries.isEmpty ? "Log a film or an episode and this page fills up." : model.detail {
            Text(detail).houseText(.body).foregroundStyle(theme.muted).padding(.top, 4)
        }
        if failed { StaleLine(text: "Couldn't refresh. Pull to try again.").padding(.horizontal, -20).padding(.top, 10) }

        if entries.isEmpty {
            Button("Find something to watch") { AppRouter.shared.open(.search) }
                .buttonStyle(HousePillStyle(wide: true))
                .padding(.top, 24)
            Button("Have your TV Time file?") { importing = true }
                .buttonStyle(HousePillStyle(kind: .soft, wide: true))
                .padding(.top, 10)
                .padding(.bottom, 14)
                .fullScreenCover(isPresented: $importing) { ImportView() }
        }
        if !model.fan.isEmpty { FavouriteFan(entries: model.fan) }
        if model.ribbon.count >= 5 {
            Text("Your favourites, by colour")
                .houseText(.section)
                .foregroundStyle(theme.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 18)
                .padding(.bottom, 12)
            ColourRibbon(colours: model.ribbon).transition(.opacity)
        }
        if model.hasHours {
            NavigationLink { StatsView() } label: { YearCard(model: model) }
                .buttonStyle(PressablePosterStyle())
                .padding(.top, 20)
        }
        if !model.counts.isEmpty {
            let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                ForEach(model.counts, id: \.label) { count in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(count.value.formatted()).houseText(.title).foregroundStyle(theme.ink).monospacedDigit()
                        Text(count.label).houseText(.caption).foregroundStyle(theme.muted)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.tint, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, 10)
        }
        links.padding(.top, 14)
    }

    @ViewBuilder
    private var links: some View {
        let badges = BadgeCatalog.badges(from: stats)
        PageRow(title: "Badges", detail: "\(badges.filter(\.earned).count) of \(badges.count) earned") { BadgesView(stats: stats) }
        if !entries.isEmpty {
            PageRow(title: "Notes", detail: "Everything you've written") {
                AppRouter.shared.diaryNotes = true
                AppRouter.shared.open(.diary)
            }
            let watched = LibraryQuery.counts(entries)[.watched, default: 0]
            PageRow(title: "Everything you've watched", detail: "\(watched.formatted()) \(watched == 1 ? "title" : "films and shows")") {
                AppRouter.shared.open(.library(.watched))
            }
        }
    }

    private var waiting: some View {
        VStack(alignment: .leading, spacing: 14) {
            SkeletonBlock(height: 34, width: 260)
            SkeletonBlock(height: 18, width: 200)
            SkeletonBlock(height: 210, radius: 26)
            SkeletonBlock(height: 150, radius: 28)
            SlowServerLine()
        }
        .padding(.top, 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }

    private func load() async {
        defer { loading = false }
        if UITestingFixtures.emptyDiary { return }
        async let library: Void = LibraryStore.shared.refresh()
        do {
            let fresh = try await DiaryService.dashboardStats()
            stats = fresh
            failed = false
            Freshness.shared.markLoaded("you")
        } catch {
            if !Task.isCancelled { failed = true }
        }
        await library
    }

    private func mixColours() async {
        let wanted = ProfileModel.coloured(entries).compactMap(\.posterPath)
        guard !wanted.isEmpty else { return }
        let found = await PosterColourStore.shared.colours(for: wanted)
        if !Task.isCancelled { withAnimation(MarqueeMotion.reduced) { colours = found } }
    }
}

/// Your photo, or your initial on a seat. Tap to change it.
private struct AvatarButton: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(AuthStore.self) private var auth
    @State private var picked: PhotosPickerItem?
    @State private var image = ProfileAvatarStore.load()

    var body: some View {
        let name = auth.profile?.firstName ?? auth.session?.firstName ?? ""
        PhotosPicker(selection: $picked, matching: .images) {
            Group {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Text(name.isEmpty ? "Y" : name.prefix(1).uppercased())
                        .font(.custom("Figtree-ExtraBold", fixedSize: 24))
                        .foregroundStyle(theme.onFill)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(theme.seat)
                }
            }
            .frame(width: 52, height: 52)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 18, bottomTrailingRadius: 18, topTrailingRadius: 22, style: .continuous))
        }
        .buttonStyle(PressablePosterStyle())
        .accessibilityLabel("Change your photo")
        .onChange(of: picked) {
            Task {
                guard let data = try? await picked?.loadTransferable(type: Data.self), let chosen = UIImage(data: data) else { return }
                image = chosen
                ProfileAvatarStore.save(chosen)
            }
        }
    }
}

/// A title, a line about it, and where it goes.
struct PageRow<Destination: View>: View {
    let title: String
    let detail: String
    private let destination: (() -> Destination)?
    private let action: () -> Void

    init(title: String, detail: String, @ViewBuilder destination: @escaping () -> Destination) {
        (self.title, self.detail, self.destination, action) = (title, detail, destination, {})
    }

    var body: some View {
        if let destination {
            NavigationLink(destination: destination) { PageRowLabel(title: title, detail: detail) }.buttonStyle(PressableRowStyle())
        } else {
            Button(action: action) { PageRowLabel(title: title, detail: detail) }.buttonStyle(PressableRowStyle())
        }
    }
}

extension PageRow where Destination == EmptyView {
    init(title: String, detail: String, action: @escaping () -> Void) {
        (self.title, self.detail, destination, self.action) = (title, detail, nil, action)
    }
}

private struct PageRowLabel: View {
    @Environment(\.marqueeTheme) private var theme
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).houseText(.row).foregroundStyle(theme.ink)
                Text(detail).houseText(.caption).foregroundStyle(theme.muted)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").font(.subheadline.weight(.semibold)).foregroundStyle(theme.muted).accessibilityHidden(true)
        }
        .padding(.vertical, 12)
        .frame(minHeight: 60)
        .overlay(alignment: .bottom) { theme.line.frame(height: 1) }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
