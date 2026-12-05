import Foundation
import Combine
import UIKit
import AuthenticationServices
import CryptoKit
import Security
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import GoogleSignIn
import PushupCore

struct ClubMember: Identifiable {
    let id: String
    let nickname: String
    let weekly: Int
    let total: Int
    let streak: Int
    let best: Int
    init(id: String, data: [String: Any]) {
        self.id = id; nickname = data["displayName"] as? String ?? "Athlete"
        weekly = (data["weeklyPushUps"] as? NSNumber)?.intValue ?? 0
        total = (data["totalPushUps"] as? NSNumber)?.intValue ?? 0
        streak = (data["streakDays"] as? NSNumber)?.intValue ?? 0
        best = (data["personalBest"] as? NSNumber)?.intValue ?? 0
    }
}
struct Club: Identifiable {
    let id: String
    let name: String
    let ownerID: String
    let members: [ClubMember]
    init(document: QueryDocumentSnapshot) {
        let data = document.data(); id = document.documentID
        name = data["name"] as? String ?? "Club"; ownerID = data["ownerId"] as? String ?? ""
        let map = data["memberStats"] as? [String: [String: Any]] ?? [:]
        members = map.map { ClubMember(id: $0.key, data: $0.value) }.sorted {
            if $0.weekly != $1.weekly { return $0.weekly > $1.weekly }
            if $0.total != $1.total { return $0.total > $1.total }
            return $0.id < $1.id
        }
    }
}

private enum ClubFailure: LocalizedError {
    case invalid(String), collision
    var errorDescription: String? {
        switch self { case .invalid(let text): return text; case .collision: return "Please try creating the club again." }
    }
}

@MainActor
final class ClubService: ObservableObject {
    @Published private(set) var userID: String?
    @Published private(set) var clubs: [Club] = []
    @Published var message: String?
    @Published var busy = false
    @Published var showAppleDeletion = false
    let configured: Bool
    private var db: Firestore?
    private var authListener: AuthStateDidChangeListenerHandle?
    private var clubsListener: ListenerRegistration?
    private var appleNonce: String?
    private var appleDeleting = false
    private var syncGeneration = 0
    var usesApple: Bool { configured && Auth.auth().currentUser?.providerData.contains { $0.providerID == "apple.com" } == true }

    static func configureIfPresent() {
        guard FirebaseApp.app() == nil, !ProcessInfo.processInfo.arguments.contains("--uitesting"),
              let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
              let options = FirebaseOptions(contentsOfFile: path) else { return }
        FirebaseApp.configure(options: options)
    }
    init() {
        configured = FirebaseApp.app() != nil
        guard let app = FirebaseApp.app() else { return }
        let database = Bundle.main.object(forInfoDictionaryKey: "FirestoreDatabaseID") as? String ?? "(default)"
        db = Firestore.firestore(app: app, database: database)
        authListener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in self?.observe(userID: user?.uid) }
        }
    }
    private func observe(userID: String?) {
        guard self.userID != userID || clubsListener == nil else { return }
        self.userID = userID; clubsListener?.remove(); clubsListener = nil; clubs = []
        guard let userID, let db else { return }
        clubsListener = db.collection("clubs").whereField("memberUids", arrayContains: userID).addSnapshotListener { [weak self] snapshot, error in
            Task { @MainActor in
                guard let self, self.userID == userID else { return }
                if let error { self.message = error.localizedDescription }
                else { self.clubs = snapshot?.documents.map(Club.init(document:)).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } ?? [] }
            }
        }
    }
    func signOut() {
        guard configured else { return }
        do { try Auth.auth().signOut(); GIDSignIn.sharedInstance.signOut(); observe(userID: nil) }
        catch { message = error.localizedDescription }
    }
    func prepareApple(_ request: ASAuthorizationAppleIDRequest, deleting: Bool = false) {
        do {
            let nonce = try Self.nonce(); appleNonce = nonce; appleDeleting = deleting
            request.requestedScopes = [.email]
            request.nonce = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
        } catch { appleNonce = nil; message = error.localizedDescription }
    }
    func completeApple(_ result: Result<ASAuthorization, Error>) async {
        guard configured, !busy else { return }
        busy = true; defer { busy = false; appleNonce = nil }
        do {
            let authorization = try result.get()
            guard let identity = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let token = identity.identityToken.flatMap({ String(data: $0, encoding: .utf8) }), let nonce = appleNonce else {
                throw ClubFailure.invalid("Apple sign-in could not be verified. Please try again.")
            }
            let credential = OAuthProvider.appleCredential(withIDToken: token, rawNonce: nonce, fullName: identity.fullName)
            if appleDeleting {
                guard let user = Auth.auth().currentUser,
                      let code = identity.authorizationCode.flatMap({ String(data: $0, encoding: .utf8) }) else {
                    throw ClubFailure.invalid("Sign in again before deleting your cloud account.")
                }
                _ = try await user.reauthenticate(with: credential)
                try await cleanCloudData(uid: user.uid)
                try await Auth.auth().revokeToken(withAuthorizationCode: code)
                try await user.delete(); showAppleDeletion = false; observe(userID: nil)
            } else { _ = try await Auth.auth().signIn(with: credential) }
        } catch { present(error) }
    }
    func signInGoogle() async {
        guard configured, !busy else { return }
        busy = true; defer { busy = false }
        do { let credential = try await googleCredential(); _ = try await Auth.auth().signIn(with: credential) }
        catch { present(error) }
    }
    private func googleCredential() async throws -> AuthCredential {
        guard let clientID = FirebaseApp.app()?.options.clientID, let presenter = Self.presenter() else {
            throw ClubFailure.invalid("Google sign-in is not configured for this iPhone app.")
        }
        let expectedScheme = clientID.split(separator: ".").reversed().joined(separator: ".")
        let schemes = (Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? [])
            .flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        guard schemes.contains(expectedScheme) else { throw ClubFailure.invalid("Google sign-in is not available in this build. Please use Sign in with Apple.") }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
        guard let token = result.user.idToken?.tokenString else { throw ClubFailure.invalid("Google did not return a sign-in token.") }
        return GoogleAuthProvider.credential(withIDToken: token, accessToken: result.user.accessToken.tokenString)
    }
    func deleteUsingGoogle() async {
        guard configured, !busy, let user = Auth.auth().currentUser else { return }
        busy = true; defer { busy = false }
        do {
            let credential = try await googleCredential()
            _ = try await user.reauthenticate(with: credential)
            try await cleanCloudData(uid: user.uid)
            try await user.delete(); GIDSignIn.sharedInstance.signOut(); observe(userID: nil)
        } catch { present(error) }
    }
    func create(name: String, snapshot: AppSnapshot) async {
        await perform {
            let (db, uid) = try self.connection()
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard (3...40).contains(name.count) else { throw ClubFailure.invalid("Use a club name with 3–40 characters.") }
            let stats = self.stats(snapshot, uid: uid)
            for attempt in 0..<5 {
                let code = InviteCode.make()
                // Reserve exactly the generated document ID and matching joinCode in one transaction.
                let clubReference = db.collection("clubs").document(code)
                do {
                    try await self.transact { transaction in
                        guard !(try transaction.getDocument(clubReference)).exists else { throw ClubFailure.collision }
                        transaction.setData(["name": name, "joinCode": code, "ownerId": uid, "memberUids": [uid], "memberStats": [uid: stats],
                                             "createdAt": FieldValue.serverTimestamp(), "updatedAt": FieldValue.serverTimestamp()], forDocument: clubReference)
                    }
                    return
                } catch ClubFailure.collision { if attempt == 4 { throw ClubFailure.collision } }
            }
        }
    }
    func join(code input: String, snapshot: AppSnapshot) async {
        await perform {
            let (db, uid) = try self.connection()
            guard let code = InviteCode.parse(input) else { throw ClubFailure.invalid("Enter a valid club code or invite link.") }
            let reference = db.collection("clubs").document(code), stats = self.stats(snapshot, uid: uid)
            try await self.transact { transaction in
                let document = try transaction.getDocument(reference)
                guard let data = document.data(), var members = data["memberUids"] as? [String], var memberStats = data["memberStats"] as? [String: Any] else {
                    throw ClubFailure.invalid("No club was found with that code.")
                }
                if members.contains(uid) { return }
                guard members.count < 50 else { throw ClubFailure.invalid("This club already has 50 members.") }
                members.append(uid); memberStats[uid] = stats
                transaction.updateData(["memberUids": members, "memberStats": memberStats, "updatedAt": FieldValue.serverTimestamp()], forDocument: reference)
            }
        }
    }
    func leave(_ club: Club) async { await perform { try await self.leaveClub(id: club.id) } }
    func deleteClub(_ club: Club) async {
        await perform { let (db, _) = try self.connection(); try await db.collection("clubs").document(club.id).delete() }
    }
    func sync(_ snapshot: AppSnapshot) async {
        guard configured, userID != nil else { return }
        syncGeneration += 1; let requestGeneration = syncGeneration
        do {
            let (db, uid) = try connection()
            let payload = stats(snapshot, uid: uid)
            let documents = try await db.collection("clubs").whereField("memberUids", arrayContains: uid).getDocuments()
            for document in documents.documents {
                guard Auth.auth().currentUser?.uid == uid, requestGeneration == syncGeneration else { return }
                try await document.reference.updateData(["memberStats.\(uid)": payload, "updatedAt": FieldValue.serverTimestamp()])
            }
        } catch { message = "Club totals could not sync. Your workout is saved on this phone. Try Sync again when connected." }
    }
    func nickname(_ snapshot: AppSnapshot) -> String {
        let custom = snapshot.clubNickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return custom.isEmpty ? "Athlete-\(userID?.suffix(4) ?? "0000")" : String(custom.prefix(30))
    }
    private func stats(_ state: AppSnapshot, uid: String) -> [String: Any] {
        let custom = state.clubNickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return ["displayName": custom.isEmpty ? "Athlete-\(uid.suffix(4))" : String(custom.prefix(30)),
                "weeklyPushUps": min(100_000, max(0, Metrics.weekly(state.sessions))),
                "totalPushUps": min(10_000_000, state.sessions.reduce(0) { $0 + $1.totalPushUps }),
                "streakDays": min(3660, Metrics.streak(state.sessions, plans: state.dailyPlans)),
                "personalBest": min(50_000, state.sessions.map(\.totalPushUps).max() ?? 0)]
    }
    private func connection() throws -> (Firestore, String) {
        guard let db, let uid = Auth.auth().currentUser?.uid else { throw ClubFailure.invalid("Sign in to access your clubs.") }
        return (db, uid)
    }
    private func leaveClub(id: String) async throws {
        let (db, uid) = try connection(), reference = db.collection("clubs").document(id)
        try await transact { transaction in
            let document = try transaction.getDocument(reference)
            guard let data = document.data(), var members = data["memberUids"] as? [String], members.contains(uid) else { return }
            var memberStats = data["memberStats"] as? [String: Any] ?? [:]
            members.removeAll { $0 == uid }; memberStats.removeValue(forKey: uid)
            if members.isEmpty { transaction.deleteDocument(reference); return }
            var changes: [String: Any] = ["memberUids": members, "memberStats": memberStats, "updatedAt": FieldValue.serverTimestamp()]
            if data["ownerId"] as? String == uid { changes["ownerId"] = members.sorted()[0] }
            transaction.updateData(changes, forDocument: reference)
        }
    }
    private func cleanCloudData(uid: String) async throws {
        let (db, current) = try connection()
        guard current == uid else { throw ClubFailure.invalid("The signed-in account changed. Please retry.") }
        let documents = try await db.collection("clubs").whereField("memberUids", arrayContains: uid).getDocuments()
        for document in documents.documents { try await leaveClub(id: document.documentID) }
        try await db.collection("users").document(uid).delete()
    }
    private func transact(_ body: @escaping (Transaction) throws -> Void) async throws {
        let (db, _) = try connection()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            db.runTransaction({ transaction, pointer -> Any? in
                do { try body(transaction) } catch { pointer?.pointee = error as NSError }
                return nil
            }, completion: { _, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            })
        }
    }
    private func perform(_ operation: () async throws -> Void) async {
        guard !busy else { return }; busy = true; defer { busy = false }
        do { try await operation() } catch { present(error) }
    }
    private func present(_ error: Error) {
        let code = (error as NSError).code
        if (error as NSError).domain == ASAuthorizationError.errorDomain && code == ASAuthorizationError.canceled.rawValue { return }
        // kGIDSignInErrorCodeCanceled in the pinned SDK's GIDSignIn.h is -5.
        if (error as NSError).domain == kGIDSignInErrorDomain && code == -5 { return }
        message = error.localizedDescription
    }
    private static func presenter() -> UIViewController? {
        var controller = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first { $0.isKeyWindow }?.rootViewController
        while let presented = controller?.presentedViewController { controller = presented }
        return controller
    }
    private static func nonce() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { throw ClubFailure.invalid("A secure sign-in request could not be created.") }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
}
