import SwiftUI
import AuthenticationServices
import GoogleSignInSwift
import PushupCore

struct ClubsView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var cloud: ClubService
    @Binding var pendingInvite: String?
    @State private var nickname = ""
    @State private var clubName = ""
    @State private var joinCode = ""
    @State private var creating = false
    @State private var joining = false
    @State private var deleteConfirm = false
    var body: some View {
        Group {
            if !cloud.configured {
                ContentUnavailableView("Clubs are being set up", systemImage: "person.3", description: Text("Your solo workouts, plans and history are ready to use. Clubs will be available when this build is connected."))
            } else if cloud.userID == nil {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        Image(systemName: "person.3.fill").font(.system(size: 56)).foregroundStyle(ClubTheme.green)
                        Text("Better together.").font(.largeTitle.bold())
                        Text("Create a private club or join friends with an invite code. Choose a nickname; your real name and email won't appear on the leaderboard.").foregroundStyle(.secondary)
                        Text("Only summary totals are shared. Your individual workout history stays on this phone.").font(.footnote).foregroundStyle(.secondary)
                        if let pendingInvite { Label("Invite ready: \(pendingInvite)", systemImage: "envelope.fill") }
                        SignInWithAppleButton(.continue) { cloud.prepareApple($0) } onCompletion: { result in Task { await cloud.completeApple(result) } }
                            .signInWithAppleButtonStyle(.white).frame(height: 50)
                        GoogleSignInButton { Task { await cloud.signInGoogle() } }.frame(height: 50)
                        if cloud.busy { ProgressView("Signing in…") }
                    }.padding(26).frame(maxWidth: 600).frame(maxWidth: .infinity).disabled(cloud.busy)
                }
            } else {
                List {
                    Section("Your club nickname") {
                        TextField(cloud.nickname(store.snapshot), text: $nickname).textInputAutocapitalization(.words).onChange(of: nickname) { _, value in if value.count > 30 { nickname = String(value.prefix(30)) } }
                        Button("Save nickname") { store.update { $0.clubNickname = nickname }; Task { await cloud.sync(store.snapshot) } }
                    }
                    Section {
                        Button("Create a club", systemImage: "plus.circle.fill") { creating = true }
                        Button("Join with a code", systemImage: "person.badge.plus") { joining = true }
                        Button("Sync my totals", systemImage: "arrow.triangle.2.circlepath") { Task { await cloud.sync(store.snapshot) } }
                    }
                    Section("Your clubs") {
                        if cloud.clubs.isEmpty { Text("Create a club or ask a friend for their invite code.").foregroundStyle(.secondary) }
                        ForEach(cloud.clubs) { club in
                            NavigationLink { ClubDetailView(clubID: club.id) } label: {
                                VStack(alignment: .leading, spacing: 5) { Text(club.name).font(.headline); Text("\(club.members.count) athletes · \(club.id)").font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                    }
                    Section("Account") {
                        Button("Sign out") { cloud.signOut() }
                        Button("Delete cloud account and club data", role: .destructive) { deleteConfirm = true }
                    }
                }.disabled(cloud.busy).overlay { if cloud.busy { ProgressView().padding(25).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16)) } }
            }
        }.navigationTitle("Clubs").onAppear { nickname = store.snapshot.clubNickname; offerInvite() }
            .onChange(of: pendingInvite) { _, _ in offerInvite() }.onChange(of: cloud.userID) { _, _ in offerInvite() }
            .alert("Create a club", isPresented: $creating) {
                TextField("Club name", text: $clubName)
                Button("Create") { Task { await cloud.create(name: clubName, snapshot: store.snapshot) } }
                Button("Cancel", role: .cancel) {}
            } message: { Text("Choose a name with 3–40 characters.") }
            .alert("Join a club", isPresented: $joining) {
                TextField("Invite code or link", text: $joinCode).textInputAutocapitalization(.characters).autocorrectionDisabled()
                Button("Join") { pendingInvite = nil; Task { await cloud.join(code: joinCode, snapshot: store.snapshot) } }
                Button("Cancel", role: .cancel) { pendingInvite = nil }
            }
            .alert("Clubs", isPresented: Binding(get: { cloud.message != nil }, set: { if !$0 { cloud.message = nil } })) {
                Button("OK") { cloud.message = nil }
            } message: { Text(cloud.message ?? "") }
            .confirmationDialog("Delete your cloud account?", isPresented: $deleteConfirm, titleVisibility: .visible) {
                Button("Delete cloud account", role: .destructive) {
                    if cloud.usesApple { cloud.showAppleDeletion = true }
                    else { Task { await cloud.deleteUsingGoogle() } }
                }
            } message: { Text("You'll confirm your identity, leave your clubs and remove your cloud profile. Local workout history is kept. Ownership transfers when other club members remain.") }
            .sheet(isPresented: $cloud.showAppleDeletion) {
                NavigationStack {
                    VStack(spacing: 24) {
                        Text("Confirm account deletion").font(.title2.bold())
                        Text("Continue with the same Apple account to remove your cloud club data and revoke Apple sign-in access.").multilineTextAlignment(.center)
                        SignInWithAppleButton(.continue) { cloud.prepareApple($0, deleting: true) } onCompletion: { result in Task { await cloud.completeApple(result) } }
                            .signInWithAppleButtonStyle(.white).frame(height: 50).disabled(cloud.busy)
                        if cloud.busy { ProgressView() }
                    }.padding(28).toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { cloud.showAppleDeletion = false }.disabled(cloud.busy) } }
                }.presentationDetents([.medium]).interactiveDismissDisabled(cloud.busy)
            }
    }
    private func offerInvite() {
        if cloud.userID != nil, let pendingInvite { joinCode = pendingInvite; joining = true }
    }
}

private struct ClubDetailView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var cloud: ClubService
    let clubID: String
    @State private var leaveConfirm = false
    @State private var deleteConfirm = false
    private var club: Club? { cloud.clubs.first { $0.id == clubID } }
    var body: some View {
        Group {
            if let club {
                List {
                    Section {
                        LabeledContent("Invite code", value: club.id).textSelection(.enabled)
                        ShareLink("Share invite", item: URL(string: "pushupclub://join?code=\(club.id)")!)
                    }
                    Section("Leaderboard · last 7 days") {
                        ForEach(Array(club.members.enumerated()), id: \.element.id) { index, member in
                            if !store.snapshot.hiddenClubMemberIDs.contains(member.id) {
                                HStack(spacing: 14) {
                                    Text("\(index + 1)").font(.title3.bold()).foregroundStyle(.secondary).frame(minWidth: 24)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(member.nickname + (member.id == cloud.userID ? " (you)" : "")).font(.headline)
                                        Text("\(member.total) lifetime · \(member.streak) day streak").font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer(); Text("\(member.weekly)").font(.title2.bold()).foregroundStyle(ClubTheme.green).monospacedDigit()
                                }.padding(.vertical, 5).contextMenu {
                                    if member.id != cloud.userID { Button("Hide this athlete", systemImage: "eye.slash") { store.update { $0.hiddenClubMemberIDs.insert(member.id) } } }
                                    Link("Report to support", destination: reportURL(club: club, member: member))
                                }
                            }
                        }
                    }
                    Section {
                        Text("Totals refresh when athletes open the app or save workouts. Devices may show different totals if their local histories differ.").font(.caption).foregroundStyle(.secondary)
                        Button("Leave club", role: .destructive) { leaveConfirm = true }
                        if club.ownerID == cloud.userID { Button("Delete club for everyone", role: .destructive) { deleteConfirm = true } }
                        Link("Report club to support", destination: reportURL(club: club, member: nil))
                    }
                }.navigationTitle(club.name).confirmationDialog("Leave this club? Ownership will transfer if needed.", isPresented: $leaveConfirm, titleVisibility: .visible) {
                    Button("Leave club", role: .destructive) { Task { await cloud.leave(club) } }
                }.confirmationDialog("Delete this club for all members?", isPresented: $deleteConfirm, titleVisibility: .visible) {
                    Button("Delete club", role: .destructive) { Task { await cloud.deleteClub(club) } }
                }
            } else { ContentUnavailableView("Club unavailable", systemImage: "person.3", description: Text("You may have left this club or it was deleted.")) }
        }.disabled(cloud.busy)
    }
    private func reportURL(club: Club, member: ClubMember?) -> URL {
        var parts = URLComponents(); parts.scheme = "mailto"; parts.path = "elevizion876@gmail.com"
        parts.queryItems = [URLQueryItem(name: "subject", value: "Pushup Club report · \(club.id)"), URLQueryItem(name: "body", value: "Club: \(club.id)\nAthlete: \(member?.id ?? "Club name")\nPlease describe the issue:\n")]
        return parts.url!
    }
}
