import AppKit
import Sparkle

/// Atualização automática com o Sparkle.
///
/// A lista de versões é o `appcast.xml` na raiz do repositório no GitHub (SUFeedURL no
/// Info.plist). Cada versão aponta para o DMG assinado e notarizado de um release do
/// GitHub e é assinada com uma chave EdDSA que só o mantenedor tem (SUPublicEDKey).
///
/// O app procura atualização uma vez por dia (SUEnableAutomaticChecks) e também pelo
/// item "Procurar atualizações…" do menu. Como o MacSenses mora na barra de menus, quando
/// a busca automática acha uma versão nova o app vem para a frente junto com a janela do
/// Sparkle, para ela não ficar escondida atrás de outros apps.
///
/// Só o app montado (MacSenses.app com SUFeedURL) liga o Sparkle; o binário solto do
/// `swift build` (diagnóstico, snapshots) não procura atualização.
@MainActor
final class Updates: NSObject, SPUStandardUserDriverDelegate {
    static let shared = Updates()

    private var controller: SPUStandardUpdaterController?

    /// Liga o Sparkle se o app tiver a lista de versões configurada.
    func start() {
        guard controller == nil, Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil else { return }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
    }

    var isAvailable: Bool { controller != nil }
    var canCheck: Bool { controller?.updater.canCheckForUpdates ?? false }

    /// "Procurar atualizações…".
    func checkForUpdates() {
        NSApp.activate(ignoringOtherApps: true)
        controller?.checkForUpdates(nil)
    }

    // MARK: SPUStandardUserDriverDelegate

    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    nonisolated func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        // App da barra de menus: traz o app para a frente para a janela do Sparkle aparecer.
        guard handleShowingUpdate, !state.userInitiated else { return }
        DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true) }
    }
}
