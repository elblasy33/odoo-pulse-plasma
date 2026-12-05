import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import ".." as UI
import "../../code/odoo.js" as Odoo

KCM.SimpleKCM {
    id: page

    property alias cfg_serverUrl: urlField.text
    property alias cfg_database: dbField.text
    property alias cfg_login: loginField.text
    property string cfg_transport: "auto"
    property int cfg_companyId: 0
    property string cfg_secretStore: "wallet"
    property string cfg_authMethod: "apikey"
    readonly property bool usePassword: cfg_authMethod === "password"
    property string keyWarning: ""             // the stored secret does not look like an Odoo API key
    property alias cfg_apiKeyPlain: plainKey.text
    property alias cfg_demoMode: demoBox.checked
    property string cfg_walletEntry

    property string walletState: "unknown"     // unknown | enabled | disabled
    property string keyState: "unknown"        // unknown | present | missing
    property string testState: ""              // "" | running | ok | error
    property string testText: ""
    property var companies: []

    readonly property string entry: Odoo.walletEntryFor(urlField.text, dbField.text, loginField.text, cfg_authMethod)
    readonly property bool canUseWallet: urlField.text.trim() !== "" && loginField.text.trim() !== ""

    UI.Secrets { id: secrets }

    function checkKey() {
        if (cfg_secretStore !== "wallet" || !canUseWallet) { keyState = "unknown"; return; }
        secrets.read(entry, (secret, found) => { keyState = found ? "present" : "missing"; checkSecret(found ? secret : ""); });
    }
    // catch the usual mistakes before the server does: wrong keyboard layout, extra text, a password pasted as key
    function checkSecret(secret) {
        if (usePassword || !secret) { keyWarning = ""; return; }
        const k = secret.replace(/\s+/g, "");
        if (Odoo.looksLikeApiKey(k)) keyWarning = "";
        else if (Odoo.hasNonLatin(k)) keyWarning = i18n("The key contains non-Latin letters: it was probably typed with another keyboard layout. Paste it again with the English layout.");
        else keyWarning = i18n("This does not look like an Odoo API key (40 characters, 0–9 and a–f; this one has %1). Copy it again from Odoo, or sign in with the password instead.", k.length);
    }
    onCfg_authMethodChanged: { keyTimer.restart(); testState = ""; }
    onEntryChanged: keyTimer.restart()
    Timer { id: keyTimer; interval: 600; onTriggered: page.checkKey() }

    Component.onCompleted: {
        secrets.status(enabled => {
            walletState = enabled ? "enabled" : "disabled";
            if (!enabled && cfg_secretStore === "wallet") cfg_secretStore = "config";
            checkKey();
        });
    }

    function withKey(cb) {
        if (cfg_secretStore === "config") { cb(plainKey.text); return; }
        secrets.read(entry, (secret, found) => cb(found ? secret : ""));
    }

    function testConnection() {
        testState = "running";
        testText = "";
        withKey(key => {
            if (!key) { testState = "error"; testText = usePassword ? i18n("No password stored yet.") : i18n("No API key stored yet."); return; }
            checkSecret(key);
            const c = new Odoo.Client({ url: urlField.text, db: dbField.text, login: loginField.text, apiKey: key,
                                        authMethod: cfg_authMethod, transport: cfg_transport, companyId: cfg_companyId });
            c.connect().then(info => {
                testState = "ok";
                if (!dbField.text && info.db) dbField.text = info.db;
                companies = info.companies || [];
                testText = i18n("Connected to Odoo %1 (%2) as %3 · %4",
                                info.version.label, info.transport === "json2" ? "JSON-2" : "JSON-RPC",
                                info.user ? info.user.name : loginField.text,
                                info.company ? info.company.name : "");
            }).catch(e => {
                testState = "error";
                testText = (e.kind === Odoo.Kind.AUTH)
                             ? (usePassword ? i18n("Login or password rejected by the server. If this user has two-step verification, use an API key.")
                                            : i18n("Login or API key rejected by the server."))
                         : (e.kind === Odoo.Kind.CONFIG && usePassword) ? i18n("This server does not accept passwords over its API; use an API key.")
                         : (e.kind === Odoo.Kind.NETWORK) ? i18n("Server unreachable. Check the URL.")
                         : String(e.message || e);
            });
        });
    }

    function detectDatabases() {
        Odoo.fetchDatabases(urlField.text).then(dbs => {
            dbModel.clear();
            dbs.forEach(d => dbModel.append({ name: d }));
            if (dbs.length === 1) dbField.text = dbs[0];
            else if (dbs.length > 1) dbMenu.open();
        }).catch(() => {
            testState = "error";
            testText = i18n("The server does not list its databases; type the name.");
        });
    }
    ListModel { id: dbModel }

    Kirigami.FormLayout {
        QQC2.CheckBox {
            id: demoBox
            Kirigami.FormData.label: i18n("Demo mode:")
            text: i18n("Show sample data (no server needed)")
        }

        Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Server") }

        QQC2.TextField {
            id: urlField
            Kirigami.FormData.label: i18n("Server URL:")
            placeholderText: "https://mycompany.odoo.com"
            Layout.minimumWidth: Kirigami.Units.gridUnit * 18
            inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase
        }
        RowLayout {
            Kirigami.FormData.label: i18n("Database:")
            QQC2.TextField {
                id: dbField
                Layout.fillWidth: true
                placeholderText: i18n("Optional when the server has one database")
            }
            QQC2.Button {
                text: i18n("Detect")
                icon.name: "edit-find"
                enabled: urlField.text.trim() !== ""
                onClicked: page.detectDatabases()
                QQC2.Menu {
                    id: dbMenu
                    Repeater {
                        model: dbModel
                        delegate: QQC2.MenuItem { text: model.name; onTriggered: dbField.text = model.name }
                    }
                }
            }
        }
        QQC2.TextField {
            id: loginField
            Kirigami.FormData.label: i18n("Login:")
            placeholderText: "user@example.com"
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhEmailCharactersOnly
        }
        QQC2.Label {
            visible: Odoo.hasNonLatin(loginField.text)
            Layout.maximumWidth: Kirigami.Units.gridUnit * 24
            wrapMode: Text.WordWrap
            color: Kirigami.Theme.neutralTextColor
            text: i18n("The login contains non-Latin letters. Was the keyboard layout switched?")
        }

        Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Sign in") }

        QQC2.ButtonGroup { id: authGroup }
        QQC2.RadioButton {
            Kirigami.FormData.label: i18n("Sign in with:")
            text: i18n("API key (recommended)")
            checked: !page.usePassword
            QQC2.ButtonGroup.group: authGroup
            autoExclusive: false
            onToggled: if (checked) page.cfg_authMethod = "apikey"
        }
        QQC2.RadioButton {
            text: i18n("Password")
            checked: page.usePassword
            QQC2.ButtonGroup.group: authGroup
            autoExclusive: false
            onToggled: if (checked) page.cfg_authMethod = "password"
        }

        QQC2.ButtonGroup { id: storeGroup }
        QQC2.RadioButton {
            QQC2.ButtonGroup.group: storeGroup
            autoExclusive: false
            Kirigami.FormData.label: page.usePassword ? i18n("Store the password:") : i18n("Store the key:")
            text: i18n("In KWallet (recommended)")
            enabled: page.walletState !== "disabled"
            checked: page.cfg_secretStore === "wallet"
            onToggled: if (checked) { page.cfg_secretStore = "wallet"; page.checkKey(); }
        }
        QQC2.RadioButton {
            QQC2.ButtonGroup.group: storeGroup
            autoExclusive: false
            text: i18n("In the widget settings (plain text)")
            checked: page.cfg_secretStore === "config"
            onToggled: if (checked) page.cfg_secretStore = "config"
        }

        RowLayout {
            visible: page.cfg_secretStore === "wallet"
            QQC2.Button {
                text: page.usePassword
                      ? (page.keyState === "present" ? i18n("Replace password…") : i18n("Set password…"))
                      : (page.keyState === "present" ? i18n("Replace key…") : i18n("Set API key…"))
                icon.name: "dialog-password"
                enabled: page.canUseWallet
                onClicked: secrets.store(page.entry, i18n("Odoo Pulse"),
                                         page.usePassword ? i18n("Odoo password for %1", loginField.text)
                                                          : i18n("API key for %1", page.entry), code => {
                    if (code === 0) { page.checkKey(); page.testConnection(); }
                    else if (code !== 3) { page.testState = "error"; page.testText = i18n("Could not write to KWallet."); }
                })
            }
            QQC2.Button {
                text: i18n("Remove")
                icon.name: "edit-delete"
                visible: page.keyState === "present"
                onClicked: secrets.remove(page.entry, () => page.checkKey())
            }
            Kirigami.Icon {
                source: page.keyState === "present" ? "dialog-ok-apply" : "dialog-warning"
                visible: page.keyState !== "unknown"
                implicitWidth: Kirigami.Units.iconSizes.small
                implicitHeight: Kirigami.Units.iconSizes.small
            }
            QQC2.Label {
                visible: page.keyState !== "unknown" || !page.canUseWallet
                text: !page.canUseWallet ? i18n("Fill in the URL and login first")
                    : page.keyState === "present" ? (page.usePassword ? i18n("Password stored in KWallet") : i18n("Key stored in KWallet"))
                    : (page.usePassword ? i18n("No password stored") : i18n("No key stored"))
                opacity: 0.8
            }
        }
        Kirigami.PasswordField {
            id: plainKey
            visible: page.cfg_secretStore === "config"
            Layout.minimumWidth: Kirigami.Units.gridUnit * 18
            placeholderText: page.usePassword ? i18n("Password") : i18n("Paste the API key")
            onTextChanged: page.checkSecret(text)
        }
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            Layout.maximumWidth: Kirigami.Units.gridUnit * 26
            visible: page.keyWarning !== ""
            type: Kirigami.MessageType.Warning
            text: page.keyWarning
        }
        QQC2.Label {
            Layout.maximumWidth: Kirigami.Units.gridUnit * 24
            wrapMode: Text.WordWrap
            font: Kirigami.Theme.smallFont
            opacity: 0.75
            text: page.usePassword
                  ? i18n("Signs in with the Odoo login and password over JSON-RPC. Does not work for users with two-step verification (use an API key then), nor on servers that switched the external API off.")
                  : i18n("Create a key in Odoo: your avatar → Preferences (My Profile) → Account Security → New API Key. The widget only reads data; a dedicated read-only user is a good idea.")
        }

        Kirigami.Separator { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Advanced") }

        QQC2.ComboBox {
            Kirigami.FormData.label: i18n("Protocol:")
            enabled: !page.usePassword          // a password always goes through JSON-RPC
            implicitContentWidthPolicy: QQC2.ComboBox.WidestText
            textRole: "text"
            valueRole: "value"
            model: [
                { value: "auto", text: i18n("Automatic (JSON-2 on Odoo 19+, otherwise JSON-RPC)") },
                { value: "json2", text: i18n("JSON-2 API (Odoo 19+)") },
                { value: "jsonrpc", text: i18n("JSON-RPC (Odoo 14–18, deprecated in 19)") }
            ]
            Component.onCompleted: currentIndex = indexOfValue(page.cfg_transport)
            onActivated: page.cfg_transport = currentValue
        }
        QQC2.ComboBox {
            Kirigami.FormData.label: i18n("Company:")
            implicitContentWidthPolicy: QQC2.ComboBox.WidestText
            enabled: page.companies.length > 1
            textRole: "name"
            valueRole: "id"
            model: [{ id: 0, name: i18n("Default company of the user") }].concat(page.companies)
            onModelChanged: currentIndex = Math.max(0, indexOfValue(page.cfg_companyId))
            onActivated: page.cfg_companyId = currentValue
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Check:")
            QQC2.Button {
                text: i18n("Test connection")
                icon.name: "network-connect"
                enabled: urlField.text.trim() !== "" && page.testState !== "running"
                onClicked: page.testConnection()
            }
            QQC2.BusyIndicator { running: page.testState === "running"; visible: running; implicitHeight: Kirigami.Units.iconSizes.medium }
        }
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            Layout.maximumWidth: Kirigami.Units.gridUnit * 26
            visible: page.testState === "ok" || page.testState === "error"
            type: page.testState === "ok" ? Kirigami.MessageType.Positive : Kirigami.MessageType.Error
            text: page.testText
        }
    }
}
