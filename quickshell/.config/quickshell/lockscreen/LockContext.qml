import QtQuick
import Quickshell
import Quickshell.Services.Pam

Scope {
	id: root
	signal unlocked()
	signal failed()

	property string currentText: ""
	property bool unlockInProgress: false
	property bool fpActive: false
	property bool passwordAuth: false
	property bool showFailure: false
	property string failMessage: ""

	function _showFailure(message) {
		root.showFailure = true
		root.failMessage = message
		root.failed()
	}

	// Kilit açıldığında ve Enter'a boş alanda basıldığında tek seferlik
	// parmak izi denemesi başlat. Başarısız olunca otomatik tekrar yok.
	function startFingerprint() {
		if (root.unlockInProgress || root.fpActive || root.passwordAuth) return
		if (root.currentText.length > 0) return
		root.showFailure = false
		root.failMessage = ""
		root.fpActive = true
		root.unlockInProgress = true
		if (!fpPam.start()) {
			root.fpActive = false
			root.unlockInProgress = false
			root._showFailure("Parmak izi başlatılamadı")
		}
	}

	function cancelFingerprint() {
		if (!root.fpActive) return
		root.fpActive = false
		root.unlockInProgress = false
		fpPam.abort()
	}

	onCurrentTextChanged: {
		// Şifre yazılmaya başlandığı anda parmak izi oturumunu iptal et;
		// kullanıcı sadece şifre alanında kalsın.
		if (currentText.length > 0) {
			root.showFailure = false
			root.failMessage = ""
			root.cancelFingerprint()
		}
	}

	Component.onCompleted: initialFingerprint.restart()

	Timer {
		id: initialFingerprint
		interval: 350
		repeat: false
		onTriggered: root.startFingerprint()
	}

	function tryUnlock() {
		if (root.passwordAuth) return
		if (currentText === "") {
			// Boş alanda Enter: parmak izini (tekrar) tek seferlik başlat.
			root.startFingerprint()
		} else {
			root.cancelFingerprint()
			root.showFailure = false
			root.failMessage = ""
			root.passwordAuth = true
			root.unlockInProgress = true
			if (!pam.start()) {
				root.passwordAuth = false
				root.unlockInProgress = false
				root._showFailure("Şifre doğrulanamadı")
			}
		}
	}

	PamContext {
		id: pam
		configDirectory: "pam"
		config: "password.conf"

		onPamMessage: {
			if (this.responseRequired) {
				this.respond(root.currentText)
			}
		}

		onCompleted: result => {
			if (!root.passwordAuth) return
			root.passwordAuth = false
			root.unlockInProgress = false
			if (result == PamResult.Success) {
				root.showFailure = false
				root.unlocked()
			} else {
				root.currentText = ""
				root._showFailure(result == PamResult.MaxTries
					? "Maksimum deneme sayısına ulaşıldı"
					: "Yanlış şifre")
			}
		}

		onError: error => {
			if (!root.passwordAuth) return
			root.passwordAuth = false
			root.unlockInProgress = false
			root.currentText = ""
			root._showFailure("PAM hatası: " + PamError.toString(error))
		}
	}

	PamContext {
		id: fpPam
		configDirectory: "pam"
		config: "fingerprint.conf"

		onPamMessage: {
			// pam_fprintd bilgi mesajları; yanıt gerektirmez.
		}

		onCompleted: result => {
			// İptal edilmiş/eski bir parmak izi oturumunun geç dönen
			// sonucu şifre alanına veya yeni denemeye karışmasın.
			if (!root.fpActive) return
			root.fpActive = false
			root.unlockInProgress = false
			if (root.currentText.length > 0 || root.passwordAuth) return
			if (result == PamResult.Success) {
				root.showFailure = false
				root.unlocked()
			} else {
				root._showFailure("Parmak izi okunamadı")
			}
		}

		onError: error => {
			if (!root.fpActive) return
			root.fpActive = false
			root.unlockInProgress = false
			if (root.currentText.length > 0 || root.passwordAuth) return
			root._showFailure("Parmak izi okunamadı")
		}
	}
}
