import SwiftUI
import UIKit

struct ReferralsView: View {
    @Environment(AppState.self) private var app
    @State private var showCopied = false

    private var link: URL {
        URL(string: "https://tarot.velocitytools.ai/r/\(app.referralCode)")
            ?? URL(string: "https://tarot.velocitytools.ai")!
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                CardSurface {
                    HStack(spacing: 12) {
                        Image(systemName: "gift.fill")
                            .foregroundStyle(Theme.gold)
                        Text("referrals.body")
                    }
                }

                CardSurface {
                    VStack(spacing: 12) {
                        Text("referrals.code")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                        Text(app.referralCode)
                            .font(.system(.title, design: .monospaced).weight(.bold))
                            .tracking(6)
                            .foregroundStyle(Theme.gold)
                        Button {
                            UIPasteboard.general.string = app.referralCode
                            showCopied = true
                        } label: {
                            Label("referrals.copy", systemImage: "doc.on.doc")
                                .font(.subheadline)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }

                ShareLink(item: link) {
                    Label("referrals.share", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())

                CardSurface {
                    HStack {
                        Text("referrals.month").font(.subheadline)
                        Spacer()
                        Text("\(app.rewardedReferralsThisMonth)/5 \(String(localized: "referrals.rewarded"))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.gold)
                    }
                }

                Text("referrals.disclaimer")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(20)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(Text("referrals.title"))
        .alert("referrals.copy", isPresented: $showCopied) {
            Button("common.ok", role: .cancel) {}
        } message: {
            Text(app.referralCode)
        }
    }
}

#Preview {
    NavigationStack { ReferralsView() }
        .environment(AppState.preview(authState: .signedIn))
}
