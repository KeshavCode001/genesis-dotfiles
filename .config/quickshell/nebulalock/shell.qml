import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Wayland

ShellRoot {
    id: root
    property string pendingPassword: ""
    property string message: ""
    property bool unlocking: false
    property bool faceEnabled: false
    property bool triedFace: false
    property bool acceptFace: false
    property bool faceMatched: false

    function finishUnlock() {
        if (!unlocking || !session.locked) return;
        unlockTimer.stop();
        session.locked = false;
        quitTimer.start();
    }

    WlSessionLock {
        id: session
        Component.onCompleted: {
            Quickshell.watchFiles = false;
            locked = true;
        }

        WlSessionLockSurface {
            color: Colors.backdrop
            LockScene {
                anchors.fill: parent
                checking: pam.active
                faceScanning: facePam.active && root.acceptFace
                faceMatched: root.faceMatched
                unlocking: root.unlocking
                onUnlockAnimationFinished: root.finishUnlock()
                message: root.message
                onSubmitted: password => {
                    if (!session.secure || pam.active || root.unlocking) return;
                    root.acceptFace = false;
                    if (facePam.active) facePam.abort();
                    root.message = "";
                    root.pendingPassword = password;
                    if (!pam.start()) {
                        root.pendingPassword = "";
                        root.message = "Authentication error";
                    }
                }
            }
        }
    }

    Process {
        command: ["sh", "-c", "test -r /etc/pam.d/genesis-face && test -f /usr/lib/security/pam_howdy.so"]
        running: true
        onExited: code => root.faceEnabled = code === 0
    }

    Timer {
        interval: 350
        running: session.secure && root.faceEnabled && !root.triedFace && !pam.active && !root.unlocking
        onTriggered: {
            root.triedFace = true;
            root.acceptFace = true;
            if (!facePam.start()) root.acceptFace = false;
        }
    }

    Timer {
        interval: 6500
        running: facePam.active
        onTriggered: {
            root.acceptFace = false;
            facePam.abort();
        }
    }

    PamContext {
        id: facePam
        config: "genesis-face"
        onPamMessage: {
            if (responseRequired) {
                root.acceptFace = false;
                abort();
            }
        }
        onCompleted: result => {
            if (root.acceptFace && result === PamResult.Success && session.secure && !pam.active) {
                root.faceMatched = true;
                root.unlocking = true;
                unlockTimer.start();
            }
            root.acceptFace = false;
        }
    }

    Timer {
        id: unlockTimer
        interval: 2500
        onTriggered: root.finishUnlock()
    }
    Timer { id: quitTimer; interval: 150; onTriggered: Qt.quit() }

    PamContext {
        id: pam
        config: "hyprlock"

        onPamMessage: {
            if (!responseRequired) return;
            const password = root.pendingPassword;
            root.pendingPassword = "";
            respond(password);
        }

        onCompleted: result => {
            root.pendingPassword = "";
            if (result === PamResult.Success) {
                root.unlocking = true;
                unlockTimer.start();
            } else {
                root.message = result === PamResult.Error ? "Authentication error" : "Password rejected";
            }
        }

        onError: {
            root.pendingPassword = "";
            root.message = "Authentication error";
        }
    }
}
