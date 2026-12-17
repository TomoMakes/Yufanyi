import AppKit
import SwiftUI

/// 「联系作者 / 获取更新」小窗：小红书、百度网盘（长期有效 + 二维码）、邮箱、GitHub。
enum ContactInfo {
    static let socialName = "TomoMakes_"
    static let baiduPanCode = "i6r8"
    static let baiduPanURL = URL(string: "https://pan.baidu.com/s/1gVOUwDNnaakvlkr5h8_QHg?pwd=i6r8")!
    static let email = "Gotosleepat9pm@gmail.com"
    static let githubReleases = URL(string: "https://github.com/TomoMakes/Yufanyi/releases")!
    static let githubIssues = URL(string: "https://github.com/TomoMakes/Yufanyi/issues")!
}

struct ContactView: View {
    private enum InlineCheckState {
        case idle
        case checking
        case upToDate
        case failed
    }

    @State private var copiedID: String?
    @State private var updateChecker = UpdateChecker.shared
    @State private var inlineCheckState: InlineCheckState = .idle

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            if let update = updateChecker.availableUpdate {
                updateBanner(update)
            } else {
                Text(L10n.contactIntro)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            if updateChecker.availableUpdate != nil {
                baiduPanCard
                xiaohongshuCard
            } else {
                xiaohongshuCard
                baiduPanCard
            }

            emailCard
            githubCard

            HStack(spacing: 8) {
                Text(L10n.contactVersionHint(AppVersion.fullVersion))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 8)
                inlineUpdateCheckControl
            }
            .padding(.top, 2)
        }
        .padding(20)
        .frame(width: 470)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func updateBanner(_ update: UpdateChecker.ReleaseInfo) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text("NEW")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Color.accentColor, in: Capsule())

                Text(L10n.newVersionMenu(update.version))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(L10n.contactCurrentVersionParen(AppVersion.version))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(L10n.contactUpdateBannerHint)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.accentColor.opacity(0.38), lineWidth: 1)
        )
    }

    private var xiaohongshuCard: some View {
        card {
            HStack(spacing: 12) {
                iconBadge(systemName: "person.crop.circle")
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.contactSocialTitle(ContactInfo.socialName))
                        .font(.headline)
                    Text(L10n.contactSocialDetail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(copiedID == "xiaohongshu" ? L10n.copied : L10n.contactCopyName) {
                    copy(ContactInfo.socialName, id: "xiaohongshu")
                }
            }
        }
    }

    private var baiduPanCard: some View {
        card {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 12) {
                        iconBadge(systemName: "arrow.down.circle")
                        VStack(alignment: .leading, spacing: 3) {
                            Text(L10n.contactBaiduTitle)
                                .font(.headline)
                            Text(L10n.contactBaiduDetail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 4) {
                                Text(L10n.contactBaiduCodeLabel)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(ContactInfo.baiduPanCode)
                                    .font(.caption.monospaced().weight(.semibold))
                                    .textSelection(.enabled)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                            }
                            .padding(.top, 2)
                        }
                    }

                    HStack(spacing: 8) {
                        Button(L10n.contactBaiduOpen) {
                            NSWorkspace.shared.open(ContactInfo.baiduPanURL)
                        }
                        .buttonStyle(.borderedProminent)

                        Button(copiedID == "baiducode" ? L10n.copied : L10n.contactBaiduCopyCode) {
                            copy(ContactInfo.baiduPanCode, id: "baiducode")
                        }
                    }
                    .padding(.leading, 40)
                }

                Spacer(minLength: 0)

                VStack(spacing: 4) {
                    Image("BaiduPanQR")
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(width: 86, height: 86)
                        .padding(4)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.5)
                        )
                    Text(L10n.contactBaiduQRCaption)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var emailCard: some View {
        card {
            HStack(spacing: 12) {
                iconBadge(systemName: "envelope")
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.contactEmailTitle)
                        .font(.headline)
                    Text(ContactInfo.email)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                Spacer()
                Button(copiedID == "email" ? L10n.copied : L10n.copy) {
                    copy(ContactInfo.email, id: "email")
                }
                if let mailto = URL(string: "mailto:\(ContactInfo.email)") {
                    Button(L10n.contactWriteEmail) {
                        NSWorkspace.shared.open(mailto)
                    }
                }
            }
        }
    }

    private var githubCard: some View {
        card {
            HStack(spacing: 12) {
                iconBadge(systemName: "chevron.left.forwardslash.chevron.right")
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.contactGitHubTitle)
                        .font(.headline)
                    Text(L10n.contactGitHubDetail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(L10n.contactDownload) {
                    NSWorkspace.shared.open(ContactInfo.githubReleases)
                }
                Button(L10n.contactReportIssue) {
                    NSWorkspace.shared.open(ContactInfo.githubIssues)
                }
            }
        }
    }

    @ViewBuilder
    private var inlineUpdateCheckControl: some View {
        switch inlineCheckState {
        case .idle:
            Button(L10n.contactCheckUpdates) {
                triggerInlineUpdateCheck()
            }
            .buttonStyle(.plain)
            .font(.caption)
            .foregroundStyle(Color.accentColor)
        case .checking:
            Text(L10n.contactCheckingUpdates)
                .font(.caption)
                .foregroundStyle(.secondary)
        case .upToDate:
            Text(L10n.contactAlreadyLatest)
                .font(.caption)
                .foregroundStyle(.secondary)
        case .failed:
            Text(L10n.contactCheckFailed)
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }

    private func triggerInlineUpdateCheck() {
        guard inlineCheckState == .idle else { return }
        inlineCheckState = .checking
        Task {
            let outcome = await updateChecker.checkForInlineStatus()
            switch outcome {
            case .updateAvailable:
                inlineCheckState = .idle
            case .upToDate:
                inlineCheckState = .upToDate
                try? await Task.sleep(for: .seconds(2.5))
                if inlineCheckState == .upToDate { inlineCheckState = .idle }
            case .failed:
                inlineCheckState = .failed
                try? await Task.sleep(for: .seconds(2.5))
                if inlineCheckState == .failed { inlineCheckState = .idle }
            }
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.5)
            )
    }

    private func iconBadge(systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Color.accentColor)
            .frame(width: 28, height: 28)
            .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private func copy(_ text: String, id: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copiedID = id
    }
}
