import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "bjorn.oma-hud-control"

  readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")
  readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")
  // Single source of truth: written only by `oma-hud-settings` (flock + tmp/mv),
  // read here through FileView and never written by this widget.
  readonly property string settingsPath: configHome + "/omarchy/oma-hud/settings.json"
  readonly property string agentPath: stateHome + "/omarchy/oma-hud/agent.json"

  readonly property int sizeMin: 260
  readonly property int sizeMax: 640

  // Mirrors of the settings file. Named apart from Item.visible / Item.opacity
  // so changing the companion never hides or fades the bar widget itself.
  property bool companionVisible: true
  property string omaHudLayer: "top"
  property string hudName: "Oma_HUD"
  property int size: 420
  property int opacityPercent: 100
  property bool allWorkspaces: true
  property bool agentEffects: true
  property bool showStats: true
  property bool showStatText: true
  property bool centerOnEmpty: true
  property bool autoAssemble: true
  property bool themeAware: true
  property bool soundEnabled: true
  property int soundVolumePercent: 50
  property string profile: "normal"
  property int glowPercent: 100
  property bool reduceMotion: false
  property bool onlineCheck: false
  property bool weatherLookup: false

  // Agent state (~/.local/state/omarchy/oma-hud/agent.json); missing = idle.
  property bool agentBusy: false
  property int agentSessions: 0
  property bool agentApproval: false
  property string agentError: ""

  property bool popupOpen: false
  readonly property bool opened: popupOpen
  // A slider being dragged owns size/opacity until it is let go, so a reload
  // triggered by our own write cannot snap the knob back mid-drag.
  property bool adjusting: false
  // Writes queued while a slider moves, coalesced into one `oma-hud-settings` call.
  property var pending: ({})

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property color ink: root.bar ? root.bar.foreground : Commons.Color.popups.text
  readonly property string fontFamily: root.bar ? root.bar.fontFamily : Commons.Style.font.family
  readonly property color accent: Commons.Color.accent

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function open() { root.popupOpen = true }
  function close() { root.popupOpen = false }

  // Settings -----------------------------------------------------------------

  function applySettings(raw) {
    var data = {}
    try { data = JSON.parse(String(raw || "{}")) } catch (e) { data = {} }
    if (!data || typeof data !== "object") data = {}

    root.companionVisible = typeof data.visible === "boolean" ? data.visible : true
    root.omaHudLayer = (data.layer === "top" || data.layer === "normal" || data.layer === "bottom") ? data.layer : "top"
    var nextName = (data.hudName === undefined || data.hudName === null) ? "" : String(data.hudName)
    nextName = nextName.replace(/\s+/g, " ").trim().slice(0, 16)
    root.hudName = nextName.length > 0 ? nextName : "Oma_HUD"
    if (hudNameField && !hudNameField.activeFocus) hudNameField.text = root.hudName
    root.allWorkspaces = typeof data.allWorkspaces === "boolean" ? data.allWorkspaces : true
    root.agentEffects = typeof data.agentEffects === "boolean" ? data.agentEffects : true
    root.showStats = typeof data.showStats === "boolean" ? data.showStats : true
    root.showStatText = typeof data.showStatText === "boolean" ? data.showStatText : true
    root.centerOnEmpty = typeof data.centerOnEmpty === "boolean" ? data.centerOnEmpty : true
    root.autoAssemble = typeof data.autoAssemble === "boolean" ? data.autoAssemble : true
    root.themeAware = typeof data.themeAware === "boolean" ? data.themeAware : true
    root.soundEnabled = typeof data.soundEnabled === "boolean" ? data.soundEnabled : true
    root.profile = (data.profile === "compact" || data.profile === "showoff" || data.profile === "custom") ? data.profile : "normal"
    root.reduceMotion = typeof data.reduceMotion === "boolean" ? data.reduceMotion : false
    root.onlineCheck = typeof data.onlineCheck === "boolean" ? data.onlineCheck : false
    root.weatherLookup = typeof data.weatherLookup === "boolean" ? data.weatherLookup : false
    var nextGlow = Number(data.glowIntensity)
    if (!root.adjusting) {
      root.glowPercent = isFinite(nextGlow)
        ? Math.max(40, Math.min(160, Math.round(nextGlow * 100)))
        : 100
    }
    var nextSoundVolume = Number(data.soundVolume)
    if (!root.adjusting) {
      root.soundVolumePercent = isFinite(nextSoundVolume)
        ? Math.max(0, Math.min(100, Math.round(nextSoundVolume * 100)))
        : 50
    }

    var nextSize = Number(data.size)
    var nextOpacity = Number(data.opacity)
    if (!root.adjusting) {
      root.size = isFinite(nextSize)
        ? Math.max(root.sizeMin, Math.min(root.sizeMax, Math.round(nextSize)))
        : 420
      root.opacityPercent = isFinite(nextOpacity)
        ? Math.max(40, Math.min(100, Math.round(nextOpacity * 100)))
        : 100
    }
  }

  function reloadSettings() { settingsFile.reload() }

  // Every write goes through the CLI: it serializes with flock and swaps the
  // file atomically, so the companion and this popup cannot clobber each other.
  function shellQuote(value) {
    return "'" + String(value).split("'").join("'\\''") + "'"
  }

  function write(key, value) {
    if (!root.bar) return
    if (root.profile !== "custom" && (key === "size" || key === "opacity" || key === "showStats" || key === "showStatText" || key === "agentEffects" || key === "glowIntensity")) {
      root.profile = "custom"
      root.bar.run("oma-hud-settings set profile custom")
    }
    var text
    if (typeof value === "boolean") text = value ? "true" : "false"
    else text = String(value)
    root.bar.run("oma-hud-settings set " + key + " " + root.shellQuote(text))
    reloadTimer.restart()
  }

  function normalizeHudName(value) {
    var name = String(value || "").replace(/\s+/g, " ").trim().slice(0, 16)
    return name.length > 0 ? name : "Oma_HUD"
  }

  function commitHudName(value) {
    var name = root.normalizeHudName(value)
    if (hudNameField) hudNameField.text = name
    if (name === root.hudName) return
    root.hudName = name
    root.write("hudName", name)
  }

  function resetHudName() {
    root.commitHudName("Oma_HUD")
  }

  function chooseProfile(key) {
    if (!root.bar) return
    if (key !== "compact" && key !== "normal" && key !== "showoff") return
    root.profile = key
    if (key === "compact") {
      root.size = 300
      root.opacityPercent = 85
      root.showStats = false
      root.agentEffects = true
      root.glowPercent = 75
    } else if (key === "showoff") {
      root.size = 540
      root.opacityPercent = 100
      root.showStats = true
      root.agentEffects = true
      root.glowPercent = 135
    } else {
      root.size = 420
      root.opacityPercent = 100
      root.showStats = true
      root.agentEffects = true
      root.glowPercent = 100
    }
    root.bar.run("oma-hud-settings preset " + key)
    reloadTimer.restart()
  }

  function setBool(key, value) {
    // `root[key]` cannot be used here: "visible" is Item.visible and would
    // hide the bar widget instead of the companion.
    if (key === "visible") root.companionVisible = value
    else if (key === "allWorkspaces") root.allWorkspaces = value
    else if (key === "agentEffects") root.agentEffects = value
    else if (key === "showStats") root.showStats = value
    else if (key === "showStatText") root.showStatText = value
    else if (key === "centerOnEmpty") root.centerOnEmpty = value
    else if (key === "autoAssemble") root.autoAssemble = value
    else if (key === "themeAware") root.themeAware = value
    else if (key === "soundEnabled") root.soundEnabled = value
    else if (key === "reduceMotion") root.reduceMotion = value
    else if (key === "onlineCheck") root.onlineCheck = value
    else if (key === "weatherLookup") root.weatherLookup = value
    else return
    root.write(key, value)
  }

  function chooseLayer(value) {
    if (value !== "top" && value !== "normal" && value !== "bottom") return
    if (root.omaHudLayer === value) return
    root.omaHudLayer = value
    root.write("layer", value)
  }

  function resetPosition() {
    root.write("x", 1452)
    root.write("y", 612)
  }

  function resetDefaults() {
    if (!root.bar) return
    root.adjusting = false
    root.pending = ({})
    writeTimer.stop()
    root.bar.run("oma-hud-settings reset")
    // Reflect defaults right away; the reload timer then confirms from disk.
    root.applySettings("")
    reloadTimer.restart()
  }

  // Coalesce slider writes so a drag issues one call per ~140 ms instead of one
  // per pixel, and keep the last value for the flush.
  function queue(key, value) {
    var next = ({})
    for (var k in root.pending) next[k] = root.pending[k]
    next[key] = value
    root.pending = next
    writeTimer.restart()
  }

  function flushPending() {
    var keys = []
    for (var k in root.pending) keys.push(k)
    for (var i = 0; i < keys.length; i++) root.write(keys[i], root.pending[keys[i]])
    root.pending = ({})
    writeTimer.stop()
    reloadTimer.restart()
  }

  // Agent state --------------------------------------------------------------

  function applyAgent(raw) {
    var data = {}
    try { data = JSON.parse(String(raw || "{}")) } catch (e) { data = {} }
    if (!data || typeof data !== "object") data = {}
    root.agentBusy = data.busy === true
    var sessions = Number(data.sessions)
    root.agentSessions = isFinite(sessions) ? Math.max(0, Math.round(sessions)) : 0
    root.agentApproval = data.approval === true
    root.agentError = typeof data.error === "string" ? data.error : ""
  }

  function agentStatusText() {
    if (root.agentApproval) return strings.t("status.approval")
    if (!root.agentBusy && root.agentError !== "") return strings.t("status.error")
    if (root.agentBusy) {
      return root.agentSessions > 1
        ? strings.t("status.busy") + " \u00d7" + root.agentSessions
        : strings.t("status.busy")
    }
    return strings.t("status.idle")
  }

  onPopupOpenChanged: {
    if (popupOpen) {
      reloadSettings()
      agentFile.reload()
      if (bodyFlick) bodyFlick.contentY = 0
    } else {
      // Commit a name typed but not yet confirmed (returns and outside clicks
      // normally settle this through editingFinished; this covers Escape).
      if (hudNameField && hudNameField.text !== root.hudName) root.commitHudName(hudNameField.text)
      root.adjusting = false
      root.flushPending()
    }
  }

  // Bar presentation ---------------------------------------------------------

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // Nerd Font md-flower (U+F024A) — present in JetBrainsMono Nerd Font.
    text: "\u{F024A}"
    active: root.companionVisible
    activeColor: root.accent
    tooltipText: strings.t("bar.tooltip")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) root.popupOpen = !root.popupOpen
    }
  }

  // Popup --------------------------------------------------------------------

  component SettingsText: Text {
    textFormat: Text.PlainText
    color: root.ink
    font.family: root.fontFamily
    font.pixelSize: Commons.Style.font.body
  }

  component HintText: Text {
    textFormat: Text.PlainText
    color: root.ink
    opacity: 0.55
    font.family: root.fontFamily
    font.pixelSize: Commons.Style.font.caption
    wrapMode: Text.WordWrap
  }

  component SectionTitle: Text {
    textFormat: Text.PlainText
    color: root.ink
    opacity: 0.7
    font.family: root.fontFamily
    font.pixelSize: Commons.Style.font.caption
    font.bold: true
    topPadding: Math.ceil(Commons.Style.font.caption * 0.15)
  }

  // Local slider: same look as PanelSlider, but wheel scrolls the panel body
  // instead of nudging the value under the pointer.
  component HudSlider: Item {
    id: slider
    property real value: 0
    property real minimum: 0
    property real maximum: 1
    property real step: 1
    property bool integer: true
    property bool dragging: false
    property real liveValue: value
    signal moved(real nextValue)
    signal released(real nextValue)

    onValueChanged: if (!dragging) liveValue = value

    readonly property real range: Math.max(0.0001, maximum - minimum)
    readonly property real progress: Math.max(0, Math.min(1, (liveValue - minimum) / range))
    readonly property real trackHeight: Math.max(4, Math.round(Commons.Style.spacing.controlHeight * 0.11))
    readonly property real knobSize: Math.max(14, Math.round(Commons.Style.spacing.controlHeight * 0.38))
    implicitWidth: Commons.Style.space(200)
    implicitHeight: Math.max(Commons.Style.space(22), knobSize + Commons.Style.spacing.md)

    Rectangle {
      id: sliderTrack
      anchors.verticalCenter: parent.verticalCenter
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.leftMargin: slider.knobSize / 2
      anchors.rightMargin: slider.knobSize / 2
      height: slider.trackHeight
      radius: height / 2
      color: Commons.Util.alpha(root.ink, 0.16)
    }

    Rectangle {
      id: sliderFill
      anchors.verticalCenter: sliderTrack.verticalCenter
      anchors.left: sliderTrack.left
      height: sliderTrack.height
      radius: sliderTrack.radius
      color: root.accent
      width: sliderTrack.width * slider.progress
      Behavior on width {
        enabled: !slider.dragging
        NumberAnimation { duration: Commons.Style.duration(140); easing.type: Easing.OutCubic }
      }
    }

    Rectangle {
      id: sliderKnob
      width: slider.knobSize
      height: slider.knobSize
      radius: width / 2
      color: root.ink
      anchors.verticalCenter: sliderTrack.verticalCenter
      x: sliderTrack.x + sliderTrack.width * slider.progress - width / 2
      scale: (sliderMouse.containsMouse || slider.dragging) ? 1.15 : 1.0
      Behavior on x {
        enabled: !slider.dragging
        NumberAnimation { duration: Commons.Style.duration(140); easing.type: Easing.OutCubic }
      }
      Behavior on scale {
        NumberAnimation { duration: Commons.Style.duration(110); easing.type: Easing.OutCubic }
      }
    }

    MouseArea {
      id: sliderMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton
      preventStealing: true

      function valueFromX(px) {
        if (sliderTrack.width <= 0) return slider.minimum
        var fraction = Math.max(0, Math.min(1, (px - sliderTrack.x) / sliderTrack.width))
        var raw = slider.minimum + fraction * slider.range
        if (slider.integer) raw = Math.round(raw)
        return Math.max(slider.minimum, Math.min(slider.maximum, raw))
      }

      onPressed: function(mouse) {
        if (mouse.button !== Qt.LeftButton) return
        slider.dragging = true
        var next = valueFromX(mouse.x)
        slider.liveValue = next
        slider.moved(next)
      }
      onPositionChanged: function(mouse) {
        if (!slider.dragging) return
        var next = valueFromX(mouse.x)
        slider.liveValue = next
        slider.moved(next)
      }
      onReleased: function(mouse) {
        if (mouse.button !== Qt.LeftButton) return
        slider.dragging = false
        slider.released(slider.liveValue)
        slider.liveValue = slider.value
      }
      onCanceled: {
        if (!slider.dragging) return
        slider.dragging = false
        slider.liveValue = slider.value
      }
      onWheel: function(wheel) {
        var dy = wheel.pixelDelta.y !== 0 ? wheel.pixelDelta.y : wheel.angleDelta.y * 0.4
        if (dy !== 0 && bodyFlick) {
          var maxY = Math.max(0, bodyFlick.contentHeight - bodyFlick.height)
          bodyFlick.contentY = Math.max(0, Math.min(maxY, bodyFlick.contentY - dy))
        }
        wheel.accepted = true
      }
    }
  }

  component SliderRow: ColumnLayout {
    id: sliderRow
    property string label
    property string valueText
    property real value
    property real minimum
    property real maximum
    property real step: 1
    property bool integer: true
    property bool dimmed: false
    signal moved(real nextValue)
    signal released(real nextValue)

    Layout.fillWidth: true
    spacing: Commons.Style.space(2)
    opacity: sliderRow.dimmed ? 0.45 : 1

    RowLayout {
      Layout.fillWidth: true
      spacing: Commons.Style.space(6)

      SettingsText {
        text: sliderRow.label
        Layout.fillWidth: true
        elide: Text.ElideRight
      }

      SettingsText {
        text: sliderRow.valueText
        color: Commons.Util.alpha(root.ink, 0.72)
        font.pixelSize: Commons.Style.font.caption
      }
    }

    HudSlider {
      Layout.fillWidth: true
      value: sliderRow.value
      minimum: sliderRow.minimum
      maximum: sliderRow.maximum
      step: sliderRow.step
      integer: sliderRow.integer
      onMoved: function(v) { sliderRow.moved(v) }
      onReleased: function(v) { sliderRow.released(v) }
    }
  }

  component ToggleRow: Item {
    id: toggleRow
    property string label
    property string hint: ""
    property bool checked: false
    signal toggled()

    Layout.fillWidth: true
    implicitHeight: contentRow.implicitHeight

    RowLayout {
      id: contentRow
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: Commons.Style.space(10)

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Commons.Style.space(1)

        SettingsText {
          text: toggleRow.label
          Layout.fillWidth: true
          wrapMode: Text.WordWrap
        }

        HintText {
          visible: toggleRow.hint.length > 0
          text: toggleRow.hint
          Layout.fillWidth: true
        }
      }

      ToggleSwitch {
        checked: toggleRow.checked
        interactive: false
        cursorRing: true
        hasCursor: toggleMouse.containsMouse
        foreground: root.ink
        accent: root.accent
        Layout.alignment: Qt.AlignVCenter
      }
    }

    MouseArea {
      id: toggleMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onWheel: function(wheel) { wheel.accepted = false }
      onClicked: toggleRow.toggled()
    }
  }

  // PopupCard needs a bar to anchor against; the preview and some host builds
  // hand a third-party widget a null one, so stand in with what it reads.
  readonly property var hostBar: root.bar ? root.bar : fallbackBar
  QtObject {
    id: fallbackBar
    readonly property string position: "top"
    readonly property int barSize: Commons.Style.bar.sizeHorizontal
    readonly property bool vertical: false
    function barSizeFor(name) { return barSize }
    function requestPopout(owner) {}
    function releasePopout(owner) {}
  }

  // KeyboardPanel (layer-shell) rather than PopupCard (xdg-popup) so the
  // HUD-name TextField can take real keyboard focus and text input.
  KeyboardPanel {
    id: popup
    anchorItem: root
    bar: root.hostBar
    owner: root
    open: root.popupOpen
    focusTarget: keyCatcher
    contentWidth: popup.fittedContentWidth(Commons.Style.space(440))
    contentHeight: popup.fittedContentHeight(panelRoot.implicitHeight, Commons.Style.space(860))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: hudNameField.activeFocus
      onCloseRequested: root.popupOpen = false

      Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: root.popupOpen
        onActivated: root.popupOpen = false
      }

      Item {
        id: panelRoot
        anchors.fill: parent
        implicitHeight: panelCol.implicitHeight

        Column {
          id: panelCol
          width: parent.width
          spacing: Commons.Style.space(10)

          // Header ------------------------------------------------------------
          Item {
            id: header
            width: parent.width
            height: Commons.Style.space(44)

            Column {
              anchors.left: parent.left
              anchors.right: headerActions.left
              anchors.rightMargin: Commons.Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              spacing: 1

              Text {
                width: parent.width
                textFormat: Text.PlainText
                text: strings.t("panel.title")
                color: root.ink
                font.family: root.fontFamily
                font.pixelSize: Commons.Style.font.subtitle
                font.bold: true
                elide: Text.ElideRight
              }

              Text {
                width: parent.width
                textFormat: Text.PlainText
                text: strings.t("panel.subtitle")
                color: root.ink
                opacity: 0.6
                font.family: root.fontFamily
                font.pixelSize: Commons.Style.font.caption
                elide: Text.ElideRight
              }
            }

            Row {
              id: headerActions
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              spacing: Commons.Style.space(6)

              Button {
                text: strings.t("panel.resetDefaults")
                tooltipText: strings.t("panel.resetDefaultsTooltip")
                fontSize: Commons.Style.font.bodySmall
                bordered: true
                foreground: root.ink
                accent: root.accent
                fontFamily: root.fontFamily
                onClicked: root.resetDefaults()
              }

              Button {
                text: "\u00d7"
                tooltipText: strings.t("panel.close")
                fontSize: Commons.Style.font.body
                horizontalPadding: Commons.Style.space(9)
                bordered: true
                foreground: root.ink
                accent: root.accent
                fontFamily: root.fontFamily
                onClicked: root.popupOpen = false
              }
            }
          }

          PanelSeparator {
            width: parent.width
            foreground: root.ink
          }

          // Scrollable body ---------------------------------------------------
          Flickable {
            id: bodyFlick
            width: parent.width
            height: Math.min(bodyCol.implicitHeight, Commons.Style.space(560))
            contentWidth: width
            contentHeight: bodyCol.implicitHeight
            clip: true
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick

            ColumnLayout {
              id: bodyCol
              width: bodyFlick.width
              spacing: Commons.Style.space(10)

              // HUD name & presets -------------------------------------------

              SectionTitle {
                text: strings.t("section.hud")
                Layout.fillWidth: true
              }

              ColumnLayout {
                Layout.fillWidth: true
                spacing: Commons.Style.space(4)

                SettingsText {
                  text: strings.t("panel.hudName")
                  font.bold: true
                  Layout.fillWidth: true
                }

                RowLayout {
                  Layout.fillWidth: true
                  spacing: Commons.Style.space(6)

                  TextField {
                    id: hudNameField
                    Layout.fillWidth: true
                    text: root.hudName
                    placeholderText: "Oma_HUD"
                    maximumLength: 16
                    selectByMouse: true
                    foreground: root.ink
                    accent: root.accent
                    font.family: root.fontFamily
                    font.pixelSize: Commons.Style.font.body
                    onEditingFinished: root.commitHudName(text)
                    Keys.onPressed: function(event) {
                      if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        root.commitHudName(text)
                        focus = false
                        event.accepted = true
                      } else if (event.key === Qt.Key_Escape) {
                        root.commitHudName(text)
                        focus = false
                        root.popupOpen = false
                        event.accepted = true
                      }
                    }
                  }

                  Button {
                    id: resetHudNameButton
                    text: strings.t("hudName.reset")
                    fontSize: Commons.Style.font.bodySmall
                    bordered: true
                    foreground: root.ink
                    accent: root.accent
                    fontFamily: root.fontFamily
                    onClicked: root.resetHudName()
                  }
                }

                HintText {
                  text: strings.t("hudName.hint")
                  Layout.fillWidth: true
                }
              }

              ColumnLayout {
                Layout.fillWidth: true
                spacing: Commons.Style.space(4)

                SettingsText {
                  text: strings.t("panel.preset")
                  font.bold: true
                  Layout.fillWidth: true
                }

                ButtonGroup {
                  value: root.profile
                  foreground: root.ink
                  accent: root.accent
                  fontFamily: root.fontFamily
                  fontSize: Commons.Style.font.bodySmall
                  options: [
                    { value: "compact", label: strings.t("preset.compact") },
                    { value: "normal", label: strings.t("preset.normal") },
                    { value: "showoff", label: strings.t("preset.showoff") }
                  ]
                  onChanged: function(val) { root.chooseProfile(val) }
                }

                HintText {
                  text: strings.t("preset.hint")
                  Layout.fillWidth: true
                }
              }

              PanelSeparator {
                Layout.fillWidth: true
                foreground: root.ink
              }

              // Appearance ----------------------------------------------------

              SectionTitle {
                text: strings.t("section.appearance")
                Layout.fillWidth: true
              }

              ColumnLayout {
                Layout.fillWidth: true
                spacing: Commons.Style.space(4)

                SettingsText {
                  text: strings.t("panel.layer")
                  font.bold: true
                  Layout.fillWidth: true
                }

                ButtonGroup {
                  value: root.omaHudLayer
                  foreground: root.ink
                  accent: root.accent
                  fontFamily: root.fontFamily
                  fontSize: Commons.Style.font.bodySmall
                  options: [
                    { value: "top", label: strings.t("layer.top") },
                    { value: "normal", label: strings.t("layer.normal") },
                    { value: "bottom", label: strings.t("layer.bottom") }
                  ]
                  onChanged: function(val) { root.chooseLayer(val) }
                }

                HintText {
                  text: strings.t("layer.hint")
                  Layout.fillWidth: true
                }
              }

              SliderRow {
                label: strings.t("panel.size")
                valueText: root.size + " px"
                value: root.size
                minimum: root.sizeMin
                maximum: root.sizeMax
                step: 10
                onMoved: function(v) { root.adjusting = true; root.size = Math.round(v); root.queue("size", root.size) }
                onReleased: function(v) { root.size = Math.round(v); root.flushPending(); root.adjusting = false }
              }

              SliderRow {
                label: strings.t("panel.opacity")
                valueText: root.opacityPercent + " %"
                value: root.opacityPercent
                minimum: 40
                maximum: 100
                step: 5
                onMoved: function(v) { root.adjusting = true; root.opacityPercent = Math.round(v); root.queue("opacity", (root.opacityPercent / 100).toFixed(2)) }
                onReleased: function(v) { root.opacityPercent = Math.round(v); root.flushPending(); root.adjusting = false }
              }

              SliderRow {
                label: strings.t("panel.glow")
                valueText: root.glowPercent + " %"
                value: root.glowPercent
                minimum: 40
                maximum: 160
                step: 5
                onMoved: function(v) { root.adjusting = true; root.glowPercent = Math.round(v); root.queue("glowIntensity", (root.glowPercent / 100).toFixed(2)) }
                onReleased: function(v) { root.glowPercent = Math.round(v); root.flushPending(); root.adjusting = false }
              }

              ToggleRow {
                label: strings.t("toggle.themeAware")
                checked: root.themeAware
                onToggled: root.setBool("themeAware", !root.themeAware)
              }

              ToggleRow {
                label: strings.t("toggle.reduceMotion")
                checked: root.reduceMotion
                onToggled: root.setBool("reduceMotion", !root.reduceMotion)
              }

              PanelSeparator {
                Layout.fillWidth: true
                foreground: root.ink
              }

              // Behavior -------------------------------------------------------

              SectionTitle {
                text: strings.t("section.behavior")
                Layout.fillWidth: true
              }

              ToggleRow {
                label: strings.t("toggle.allWorkspaces")
                checked: root.allWorkspaces
                onToggled: root.setBool("allWorkspaces", !root.allWorkspaces)
              }

              ToggleRow {
                label: strings.t("toggle.centerOnEmpty")
                checked: root.centerOnEmpty
                onToggled: root.setBool("centerOnEmpty", !root.centerOnEmpty)
              }

              ToggleRow {
                label: strings.t("toggle.autoAssemble")
                checked: root.autoAssemble
                onToggled: root.setBool("autoAssemble", !root.autoAssemble)
              }

              ToggleRow {
                label: strings.t("toggle.agentEffects")
                checked: root.agentEffects
                onToggled: root.setBool("agentEffects", !root.agentEffects)
              }

              ToggleRow {
                label: strings.t("toggle.onlineCheck")
                hint: strings.t("onlineCheck.hint")
                checked: root.onlineCheck
                onToggled: root.setBool("onlineCheck", !root.onlineCheck)
              }

              ToggleRow {
                label: strings.t("toggle.weatherLookup")
                hint: strings.t("weatherLookup.hint")
                checked: root.weatherLookup
                onToggled: root.setBool("weatherLookup", !root.weatherLookup)
              }

              PanelSeparator {
                Layout.fillWidth: true
                foreground: root.ink
              }

              // Stats & sound --------------------------------------------------

              SectionTitle {
                text: strings.t("section.stats")
                Layout.fillWidth: true
              }

              ToggleRow {
                label: strings.t("toggle.stats")
                checked: root.showStats
                onToggled: root.setBool("showStats", !root.showStats)
              }

              ToggleRow {
                label: strings.t("toggle.statText")
                hint: strings.t("statText.hint")
                checked: root.showStatText
                onToggled: root.setBool("showStatText", !root.showStatText)
              }

              ToggleRow {
                label: strings.t("toggle.sound")
                checked: root.soundEnabled
                onToggled: root.setBool("soundEnabled", !root.soundEnabled)
              }

              SliderRow {
                label: strings.t("panel.soundVolume")
                valueText: root.soundVolumePercent + " %"
                value: root.soundVolumePercent
                minimum: 0
                maximum: 100
                step: 5
                dimmed: !root.soundEnabled
                onMoved: function(v) { root.adjusting = true; root.soundVolumePercent = Math.round(v); root.queue("soundVolume", (root.soundVolumePercent / 100).toFixed(2)) }
                onReleased: function(v) { root.soundVolumePercent = Math.round(v); root.flushPending(); root.adjusting = false }
              }

              PanelSeparator {
                Layout.fillWidth: true
                foreground: root.ink
              }

              // Companion & status --------------------------------------------

              SectionTitle {
                text: strings.t("section.companion")
                Layout.fillWidth: true
              }

              ToggleRow {
                label: strings.t("toggle.visible")
                checked: root.companionVisible
                onToggled: root.setBool("visible", !root.companionVisible)
              }

              Button {
                Layout.fillWidth: true
                text: strings.t("reset.position")
                tooltipText: strings.t("reset.tooltip")
                bordered: true
                foreground: root.ink
                accent: root.accent
                fontFamily: root.fontFamily
                onClicked: root.resetPosition()
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Commons.Style.space(6)

                Rectangle {
                  Layout.preferredWidth: Commons.Style.space(7)
                  Layout.preferredHeight: Commons.Style.space(7)
                  radius: Commons.Style.space(7) / 2
                  Layout.alignment: Qt.AlignVCenter
                  color: root.agentApproval ? root.accent
                    : ((!root.agentBusy && root.agentError !== "") ? Commons.Color.urgent
                      : (root.agentBusy ? root.accent : root.ink))
                  opacity: (root.agentBusy || root.agentApproval || root.agentError !== "") ? 1 : 0.25
                  Behavior on opacity { NumberAnimation { duration: Commons.Style.duration(160) } }
                }

                SettingsText {
                  text: strings.t("status.agent")
                  color: Commons.Util.alpha(root.ink, 0.55)
                  font.pixelSize: Commons.Style.font.caption
                }

                SettingsText {
                  text: root.agentStatusText()
                  color: (!root.agentBusy && root.agentError !== "") ? Commons.Color.urgent : root.ink
                  opacity: (root.agentBusy || root.agentApproval || root.agentError !== "") ? 1 : 0.7
                  font.pixelSize: Commons.Style.font.caption
                  font.bold: root.agentBusy || root.agentApproval || root.agentError !== ""
                  Layout.fillWidth: true
                  elide: Text.ElideRight
                }
              }

              Item { Layout.preferredHeight: Commons.Style.space(2) }
            }
          }
        }
      }
    }
  }

  // Escape closes from anywhere in the panel (including when focus rests on a
  // button rather than the key catcher).
  Shortcut {
    sequence: "Escape"
    context: Qt.WindowShortcut
    enabled: root.popupOpen
    onActivated: root.popupOpen = false
  }

  IpcHandler {
    target: "bjorn.oma-hud-control"

    function show() { root.popupOpen = true }
    function hide() { root.popupOpen = false }
    function toggle() { root.popupOpen = !root.popupOpen }
    function refresh() { root.reloadSettings() }
  }

  // File watching ------------------------------------------------------------

  FileView {
    id: settingsFile
    path: root.settingsPath
    watchChanges: true
    printErrors: false
    onLoaded: root.applySettings(text())
    onLoadFailed: root.applySettings("")
    onFileChanged: reload()
  }

  FileView {
    id: agentFile
    path: root.agentPath
    watchChanges: true
    printErrors: false
    onLoaded: root.applyAgent(text())
    onLoadFailed: root.applyAgent("")
    onFileChanged: reload()
  }

  // The agent file may not exist yet when the widget loads, so poll it slowly
  // as a backstop for a watcher that cannot attach to a missing path.
  Timer {
    interval: 4000
    running: true
    repeat: true
    onTriggered: agentFile.reload()
  }

  Timer {
    id: writeTimer
    interval: 140
    repeat: false
    onTriggered: root.flushPending()
  }

  Timer {
    id: reloadTimer
    interval: 300
    repeat: false
    onTriggered: root.reloadSettings()
  }
}
