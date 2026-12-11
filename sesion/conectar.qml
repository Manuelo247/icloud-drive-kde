// Ventanas de conexión de iCloud Drive. La lanza icloud_conectar.sh con el lanzador (conectar/main.cpp):
//   icloud-drive-conectar -- login  <archivo-salida> <correo guardado> <avisos: si|no>   (o: QML_XHR_ALLOW_FILE_WRITE=1 qml conectar.qml -- …)
//   icloud-drive-conectar -- codigo <archivo-salida>
// Escribe lo tecleado como JSON en <archivo-salida> y sale con 0; si se cancela, sale con 1.
// No usa console.log: en una sesión gráfica Qt lo manda al registro del sistema (journald),
// y ahí acabaría la contraseña.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ApplicationWindow {
    id: ventana
    readonly property var args: Qt.application.arguments.slice(Qt.application.arguments.indexOf("--") + 1)
    readonly property string paso: args[0] || "login"

    title: "iCloud Drive"
    // tamaño fijo según el contenido (min/max atados a `height` congelaban la ventana en 36 px)
    readonly property real alto: columna.implicitHeight + 2 * Kirigami.Units.gridUnit
    width: 420
    height: alto
    minimumWidth: 420; maximumWidth: 420
    minimumHeight: alto; maximumHeight: alto
    flags: Qt.Dialog
    visible: true

    property bool enviando: false
    function terminar(datos) {
        if (enviando) return
        enviando = true
        // la escritura de archivos por XHR solo funciona asíncrona
        const x = new XMLHttpRequest()
        x.onreadystatechange = () => { if (x.readyState === XMLHttpRequest.DONE) Qt.exit(0) }
        x.open("PUT", "file://" + args[1])
        x.send(JSON.stringify(datos))
    }
    function cancelar() { Qt.exit(1) }

    Shortcut { sequence: "Escape"; onActivated: ventana.cancelar() }

    ColumnLayout {
        id: columna
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Kirigami.Units.gridUnit }
        spacing: Kirigami.Units.largeSpacing

        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Icon { source: "icloud-drive"; fallback: "folder-cloud"; Layout.preferredWidth: Kirigami.Units.iconSizes.large; Layout.preferredHeight: width }
            ColumnLayout {
                spacing: 0
                Kirigami.Heading {
                    level: 2
                    text: ventana.paso === "codigo" ? "Código de verificación" : "Conectar iCloud Drive"
                }
                Label {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    opacity: 0.8
                    text: ventana.paso === "codigo"
                          ? "Escribe el código de 6 cifras que apareció en tu iPhone."
                          : "Usa tu Apple ID y tu contraseña normal."
                }
            }
        }

        // --- Correo y contraseña ------------------------------------------------------------
        ColumnLayout {
            visible: ventana.paso === "login"
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Label { text: "Correo"; }
            TextField {
                id: correo
                Layout.fillWidth: true
                text: ventana.args[2] || ""
                placeholderText: "nombre@icloud.com"
                inputMethodHints: Qt.ImhEmailCharactersOnly | Qt.ImhNoAutoUppercase
                focus: ventana.paso === "login" && text === ""
                onAccepted: clave.forceActiveFocus()
            }
            Label { text: "Contraseña"; Layout.topMargin: Kirigami.Units.smallSpacing }
            TextField {
                id: clave
                Layout.fillWidth: true
                echoMode: TextInput.Password
                focus: ventana.paso === "login" && correo.text !== ""
                onAccepted: botonLogin.clicked()
            }
            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                opacity: 0.6
                font: Kirigami.Theme.smallFont
                text: "No se guarda en ningún archivo de este proyecto; rclone la guarda en su configuración."
            }
            CheckBox {
                id: avisos
                Layout.topMargin: Kirigami.Units.smallSpacing
                text: "Avisarme antes de que caduque la sesión"
                checked: ventana.args[3] !== "no"   // estado actual del temporizador de avisos
            }
        }

        // --- Código en 6 cuadritos ----------------------------------------------------------
        RowLayout {
            visible: ventana.paso === "codigo"
            Layout.alignment: Qt.AlignHCenter
            spacing: Kirigami.Units.smallSpacing

            Repeater {
                id: cuadros
                model: 6
                TextField {
                    required property int index
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 2.4
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 2.8
                    horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: Kirigami.Units.gridUnit * 1.3
                    inputMethodHints: Qt.ImhDigitsOnly
                    validator: RegularExpressionValidator { regularExpression: /[0-9]*/ }
                    focus: ventana.paso === "codigo" && index === 0
                    Accessible.name: "Cifra " + (index + 1) + " de 6"

                    onTextEdited: {
                        // pegar el código entero en cualquier cuadro lo reparte por todos
                        if (text.length > 1) { ventana.repartir(index, text); return }
                        if (text.length === 1) ventana.siguiente(index)
                    }
                    Keys.onPressed: (e) => {
                        if (e.key === Qt.Key_Backspace && text === "" && index > 0) {
                            const anterior = cuadros.itemAt(index - 1)
                            anterior.text = ""
                            anterior.forceActiveFocus()
                            e.accepted = true
                        } else if (e.key === Qt.Key_Left && index > 0) {
                            cuadros.itemAt(index - 1).forceActiveFocus(); e.accepted = true
                        } else if (e.key === Qt.Key_Right && index < 5) {
                            cuadros.itemAt(index + 1).forceActiveFocus(); e.accepted = true
                        }
                    }
                    onActiveFocusChanged: if (activeFocus) selectAll()
                }
            }
        }

        RowLayout {
            Layout.topMargin: Kirigami.Units.largeSpacing
            Item { Layout.fillWidth: true }
            Button { text: "Cancelar"; icon.name: "dialog-cancel"; onClicked: ventana.cancelar() }
            Button {
                id: botonLogin
                visible: ventana.paso === "login"
                text: "Continuar"
                icon.name: "go-next"
                enabled: correo.text.includes("@") && clave.text.length > 0
                onClicked: if (enabled) ventana.terminar({ correo: correo.text.trim(), clave: clave.text, avisos: avisos.checked })
            }
            Button {
                visible: ventana.paso === "codigo"
                text: "Verificar"
                icon.name: "dialog-ok"
                enabled: ventana.codigo().length === 6
                onClicked: if (enabled) ventana.terminar({ codigo: ventana.codigo() })
            }
        }
    }

    function codigo() {
        let c = ""
        for (let i = 0; i < 6; i++) { const t = cuadros.itemAt(i); c += t ? t.text : "" }
        return c
    }
    function siguiente(i) {
        if (i < 5) cuadros.itemAt(i + 1).forceActiveFocus()
        else if (codigo().length === 6) terminar({ codigo: codigo() })   // último cuadro: se envía solo
    }
    function repartir(desde, texto) {
        const cifras = texto.replace(/[^0-9]/g, "")
        const inicio = cifras.length >= 6 ? 0 : desde
        for (let i = 0; i < cifras.length && inicio + i < 6; i++) cuadros.itemAt(inicio + i).text = cifras[i]
        const ultimo = Math.min(inicio + cifras.length, 6) - 1
        siguiente(ultimo)
    }
}
