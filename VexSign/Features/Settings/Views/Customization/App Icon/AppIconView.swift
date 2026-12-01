//  AppIconView.swift
//  VexSign

import SwiftUI
import NimbleViews
import NimbleExtensions

// MARK: - View extension: Model
extension AppIconView {
    struct AltIcon: Identifiable, Equatable {
        var displayName: String
        var subtitle: String
        var key: String?
        var previewAsset: String?
        var accentHex: String
        var image: UIImage
        var id: String { key ?? "AppIcon-Default" }

        init(
            displayName: String,
            subtitle: String,
            key: String? = nil,
            previewAsset: String? = nil,
            accentHex: String
        ) {
            self.displayName = displayName
            self.subtitle = subtitle
            self.key = key
            self.previewAsset = previewAsset
            self.accentHex = accentHex
            image = Self.resolvePreview(key: key, previewAsset: previewAsset)
        }

        static func == (lhs: AltIcon, rhs: AltIcon) -> Bool {
            lhs.id == rhs.id
                && lhs.displayName == rhs.displayName
                && lhs.subtitle == rhs.subtitle
                && lhs.accentHex == rhs.accentHex
        }

        private static func resolvePreview(key: String?, previewAsset: String?) -> UIImage {
            if let previewAsset, let assetImage = UIImage(named: previewAsset) {
                return assetImage
            }
            return AppIconView.altImage(key)
        }
    }

    private static let previewAssetByKey: [String: String] = [
        "AppIcon-StoreBlue": "AppIconPreview-StoreBlue",
        "AppIcon-SkyMint": "AppIconPreview-SkyMint",
        "AppIcon-BerrySunset": "AppIconPreview-BerrySunset",
        "AppIcon-ObsidianFrost": "AppIconPreview-ObsidianFrost",
        "AppIcon-Clear": "AppIconPreview-Clear"
    ]

    static let featuredIcons: [AltIcon] = [
        AltIcon(
            displayName: "Default",
            subtitle: "Liquid Glass",
            key: nil,
            previewAsset: "AppLogo",
            accentHex: "#848EF9"
        ),
        AltIcon(
            displayName: "Store Blue",
            subtitle: "Cobalt Studio",
            key: "AppIcon-StoreBlue",
            previewAsset: "AppIconPreview-StoreBlue",
            accentHex: "#0A7AFF"
        ),
        AltIcon(
            displayName: "Sky Mint",
            subtitle: "Aqua Breeze",
            key: "AppIcon-SkyMint",
            previewAsset: "AppIconPreview-SkyMint",
            accentHex: "#14B8A6"
        ),
        AltIcon(
            displayName: "Berry Sunset",
            subtitle: "Coral Violet",
            key: "AppIcon-BerrySunset",
            previewAsset: "AppIconPreview-BerrySunset",
            accentHex: "#D946EF"
        ),
        AltIcon(
            displayName: "Obsidian Frost",
            subtitle: "Midnight Ice",
            key: "AppIcon-ObsidianFrost",
            previewAsset: "AppIconPreview-ObsidianFrost",
            accentHex: "#64748B"
        ),
        AltIcon(
            displayName: "Clear Glass",
            subtitle: "Dark Prism",
            key: "AppIcon-Clear",
            previewAsset: "AppIconPreview-Clear",
            accentHex: "#5394F7"
        )
    ]

    static let classicIcons: [AltIcon] = [
        AltIcon(displayName: "VexSign Desktop", subtitle: "VexSign Studio", key: "V2Mac", accentHex: "#848EF9"),
        AltIcon(displayName: "VexSign Classic", subtitle: "VexSign Studio", key: "V1", accentHex: "#4860E8"),
        AltIcon(displayName: "VexSign Classic Mac", subtitle: "VexSign Studio", key: "V1Mac", accentHex: "#4161F1"),
        AltIcon(displayName: "VexSign Origin", subtitle: "VexSign Studio", key: "V0", accentHex: "#5394F7"),
        AltIcon(displayName: "VexSign Supporter", subtitle: "VexSign Studio", key: "Donor", accentHex: "#B496DC"),
        AltIcon(displayName: "Wing Edition", subtitle: "Wingio", key: "Wing", accentHex: "#5394F7")
    ]

    static var allIcons: [AltIcon] {
        featuredIcons + classicIcons
    }

    static func iconOption(for key: String?) -> AltIcon {
        allIcons.first { $0.key == key } ?? featuredIcons[0]
    }

    static func altImage(_ name: String?) -> UIImage {
        guard let name, !name.isEmpty else {
            return UIImage(named: "AppLogo") ?? UIImage()
        }
        if let previewName = previewAssetByKey[name], let assetImage = UIImage(named: previewName) {
            return assetImage
        }
        for scaleSuffix in ["@3x", "@2x", ""] {
            let directPath = Bundle.main.bundleURL.appendingPathComponent("\(name)\(scaleSuffix).png")
            if let fileImage = UIImage(contentsOfFile: directPath.path) {
                return fileImage
            }
            for folder in ["Icons/Main", "Icons/Wing"] {
                let nested = Bundle.main.bundleURL
                    .appendingPathComponent(folder)
                    .appendingPathComponent("\(name)\(scaleSuffix).png")
                if let nestedImage = UIImage(contentsOfFile: nested.path) {
                    return nestedImage
                }
            }
        }
        return UIImage(named: name) ?? UIImage(named: "AppLogo") ?? UIImage()
    }
}

// MARK: - View
struct AppIconView: View {
    @Binding var currentIcon: String?
    @AppStorage("VexSign.userTintColor") private var _selectedColorHex: String = "#848ef9"
    @AppStorage("VexSign.syncIconAccentTint") private var _syncAccentTint: Bool = true

    private let _gridColumns = [
        GridItem(.adaptive(minimum: 102, maximum: 140), spacing: 12)
    ]

    private var _activeOption: AltIcon {
        Self.iconOption(for: currentIcon)
    }

    // MARK: Body
    var body: some View {
        NBList(.localized("App Icon")) {
            Section {
                _livePreviewBanner
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } header: {
                Text(.localized("Live Preview"))
            }

            NBSection(.localized("App Store Studio")) {
                LazyVGrid(columns: _gridColumns, spacing: 12) {
                    ForEach(Self.featuredIcons) { icon in
                        _gridCard(for: icon)
                    }
                }
                .padding(.vertical, 6)

                Toggle(.localized("Match App Accent Tint"), isOn: $_syncAccentTint)
                    .tint(Color.userTint)
            } footer: {
                Text(.localized(
                    "Select a Home Screen icon preset. When accent sync is enabled, VexSign harmonizes buttons and highlights with your chosen icon."
                ))
            }

            NBSection(.localized("Classic Editions")) {
                ForEach(Self.classicIcons) { icon in
                    _classicRow(for: icon)
                }
            }
        }
        .onAppear {
            if UIApplication.shared.supportsAlternateIcons {
                currentIcon = UIApplication.shared.alternateIconName
            }
        }
    }
}

// MARK: - Subviews & Actions
extension AppIconView {
    @ViewBuilder
    private var _livePreviewBanner: some View {
        let active = _activeOption
        let accent = Color(hex: active.accentHex)
        HStack(spacing: 16) {
            Image(uiImage: active.image)
                .resizable()
                .scaledToFit()
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8)
                )
                .shadow(color: accent.opacity(0.28), radius: 10, y: 4)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(active.displayName)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Image(systemName: "checkmark.seal.fill")
                        .font(.caption)
                        .foregroundStyle(Color.userTint)
                }
                Text(active.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Circle()
                        .fill(accent)
                        .frame(width: 8, height: 8)
                    Text(active.accentHex.uppercased())
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 2)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Theme.separator, lineWidth: 0.75)
        )
    }

    @ViewBuilder
    private func _gridCard(for icon: AltIcon) -> some View {
        let isSelected = currentIcon == icon.key
        let accent = Color(hex: icon.accentHex)
        Button {
            _select(icon)
        } label: {
            VStack(spacing: 8) {
                ZStack(alignment: .bottomTrailing) {
                    Image(uiImage: icon.image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
                        )
                        .shadow(color: accent.opacity(isSelected ? 0.34 : 0.16), radius: isSelected ? 8 : 4, y: 3)

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white, Color.userTint)
                            .background(Circle().fill(Theme.card).padding(2))
                            .offset(x: 5, y: 5)
                    }
                }

                VStack(spacing: 2) {
                    Text(icon.displayName)
                        .font(.caption.weight(isSelected ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(icon.subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.userTint : Color.primary.opacity(0.07),
                        lineWidth: isSelected ? 2 : 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("\(icon.displayName), \(icon.subtitle)"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func _classicRow(for icon: AltIcon) -> some View {
        let isSelected = currentIcon == icon.key
        Button {
            _select(icon)
        } label: {
            HStack(spacing: 14) {
                Image(uiImage: icon.image)
                    .appIconStyle(size: 48)

                NBTitleWithSubtitleView(
                    title: icon.displayName,
                    subtitle: icon.subtitle,
                    linelimit: 1
                )

                Spacer(minLength: 0)

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.userTint)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @MainActor
    private func _select(_ icon: AltIcon) {
        Haptics.lightImpact()
        guard currentIcon != icon.key else {
            if _syncAccentTint {
                _applyAccentTint(icon.accentHex)
            }
            return
        }
        guard UIApplication.shared.supportsAlternateIcons else {
            Toast.error(.localized("Alternate Home Screen icons are not supported on this device."))
            return
        }
        UIApplication.shared.setAlternateIconName(icon.key) { error in
            Task { @MainActor in
                if let error {
                    Haptics.error()
                    Toast.error(error.localizedDescription)
                    return
                }
                UserDefaults.standard.set(icon.key ?? "", forKey: "VexSign.selectedAppIcon")
                VexIconCache.shared.invalidateAll()
                withAppAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                    currentIcon = UIApplication.shared.alternateIconName
                    if _syncAccentTint {
                        _applyAccentTint(icon.accentHex)
                    }
                }
            }
        }
    }

    @MainActor
    private func _applyAccentTint(_ hex: String) {
        _selectedColorHex = hex
        UIApplication.topViewController()?.view.window?.tintColor = UIColor(Color(hex: hex))
    }
}
