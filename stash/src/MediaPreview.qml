import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtMultimedia
import "Format.js" as Format

// Video and audio, playing as soon as they show, through Qt Multimedia's
// FFmpeg backend. Click the picture or press K to pause.
Item {
    id: media

    readonly property bool isVideo: previewer.viewer === "video"
    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState

    function toggle() { media.playing ? player.pause() : player.play() }
    function seek(seconds) { player.position = Math.max(0, Math.min(player.duration, player.position + seconds * 1000)) }

    function clock(ms) {
        const total = Math.floor(ms / 1000)
        const h = Math.floor(total / 3600)
        const m = Math.floor(total / 60) % 60
        const s = total % 60
        const two = v => (v < 10 ? Format.integer(0) : "") + Format.integer(v)
        return h > 0 ? Format.integer(h) + ":" + two(m) + ":" + two(s) : Format.integer(m) + ":" + two(s)
    }

    MediaPlayer {
        id: player
        source: previewer.url
        videoOutput: video
        audioOutput: AudioOutput { }
        // Autoplay off by default (Phase 12.3); user presses K, Space or clicks Play.
        autoPlay: false
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            VideoOutput {
                id: video
                anchors.fill: parent
                visible: media.isVideo
                fillMode: VideoOutput.PreserveAspectFit
            }

            // Audio shows its cover art when the file has one (the installed
            // thumbnailer pulls it out), and its title and artist.
            ColumnLayout {
                anchors.centerIn: parent
                visible: !media.isVideo
                spacing: 16
                Image {
                    id: cover
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 320
                    Layout.preferredHeight: 320
                    visible: status === Image.Ready
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    source: !media.isVideo && previewer.item.path ? Format.thumb(previewer.item.path, previewer.item.mime, 512, previewer.item.modified) : ""
                }
                Glyph {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !cover.visible
                    name: "audio"
                    size: 120
                    scaled: false
                    stroke: 1.2
                    color: theme.accent
                }
                StashText {
                    Layout.alignment: Qt.AlignHCenter
                    text: player.metaData.stringValue(MediaMetaData.Title) || previewer.item.name || ""
                    color: theme.brightForeground
                    size: 16
                    font.weight: Font.DemiBold
                }
                StashText {
                    Layout.alignment: Qt.AlignHCenter
                    text: player.metaData.stringValue(MediaMetaData.ContributingArtist) || player.metaData.stringValue(MediaMetaData.AlbumArtist) || ""
                    visible: text.length > 0
                    color: theme.secondaryForeground
                }
                // Real audio waveform peaks extracted via ffmpeg when available (Phase 12.3).
                Row {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !media.isVideo && previewer.waveform && previewer.waveform.length > 0
                    spacing: 2
                    height: 44
                    Repeater {
                        model: previewer.waveform || []
                        Rectangle {
                            required property real modelData
                            required property int index
                            anchors.verticalCenter: parent.verticalCenter
                            width: 3
                            height: Math.max(4, Math.round(modelData * 40))
                            radius: 1.5
                            color: player.duration > 0 && (index / previewer.waveform.length) <= (player.position / player.duration)
                                   ? theme.accent : Qt.alpha(theme.foreground, 0.35)
                        }
                    }
                }
            }

            TapHandler { onTapped: media.toggle() }

            StashText {
                anchors.centerIn: parent
                width: parent.width - 96
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                visible: player.error !== MediaPlayer.NoError
                text: qsTr("Couldn't play this file: %1").arg(player.errorString)
                color: theme.foreground
            }
        }

        // Video timeline scrub-thumbnails extracted via ffmpeg when available (Phase 12.3).
        Row {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 6
            Layout.bottomMargin: 6
            visible: media.isVideo && previewer.videoThumbnails && previewer.videoThumbnails.length > 0
            spacing: 6
            Repeater {
                model: previewer.videoThumbnails || []
                Rectangle {
                    required property var modelData
                    width: 112
                    height: 64
                    color: theme.lighterBackground
                    border.width: 1
                    border.color: Qt.alpha(theme.foreground, 0.2)
                    radius: Math.min(theme.radius, 4)
                    clip: true
                    Image {
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        source: modelData.src || ""
                    }
                    StashText {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 3
                        size: 10
                        color: theme.brightForeground
                        text: media.clock(Math.round((modelData.time || 0) * 1000))
                    }
                    TapHandler {
                        onTapped: player.position = Math.round((modelData.time || 0) * 1000)
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Math.max(Math.round(52 * theme.textScale), Math.ceil(controlsRow.implicitHeight) + 8)
            color: theme.background

            // Time runs left to right in every language, as the seek keys
            // (Shift+← back, Shift+→ ahead) do.
            RowLayout {
                id: controlsRow
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 24
                spacing: 12
                LayoutMirroring.enabled: false
                LayoutMirroring.childrenInherit: true
                IconButton {
                    glyph: media.playing ? "pause" : "play"
                    text: media.playing ? qsTr("Pause (K)") : qsTr("Play (K)")
                    onClicked: media.toggle()
                }
                StashText {
                    text: media.clock(player.position)
                    color: theme.foreground
                    size: 12
                }
                Slider {
                    Layout.fillWidth: true
                    from: 0
                    to: Math.max(1, player.duration)
                    value: player.position
                    enabled: player.seekable
                    focusPolicy: Qt.NoFocus
                    onMoved: player.position = value
                }
                StashText {
                    text: media.clock(player.duration)
                    color: theme.secondaryForeground
                    size: 12
                }
                PlainButton {
                    visible: player.audioTracks && player.audioTracks.length > 1
                    text: qsTr("Audio %1").arg(player.activeAudioTrack + 1)
                    onClicked: player.activeAudioTrack = (player.activeAudioTrack + 1) % player.audioTracks.length
                }
                PlainButton {
                    visible: player.subtitleTracks && player.subtitleTracks.length > 0
                    text: player.activeSubtitleTrack >= 0 ? qsTr("Sub %1").arg(player.activeSubtitleTrack + 1) : qsTr("Subs Off")
                    onClicked: player.activeSubtitleTrack = player.activeSubtitleTrack + 1 >= player.subtitleTracks.length ? -1 : player.activeSubtitleTrack + 1
                }
                IconButton {
                    visible: player.duration > 0
                    glyph: "open"
                    text: qsTr("Open in external player at current position")
                    onClicked: previewer.openAtPosition(Math.floor(player.position / 1000))
                }
                StashText {
                    visible: text.length > 0
                    size: 11
                    color: theme.secondaryForeground
                    text: {
                        const parts = []
                        const codec = player.metaData.stringValue(MediaMetaData.VideoCodec) || player.metaData.stringValue(MediaMetaData.AudioCodec)
                        if (codec) parts.push(codec)
                        const res = player.metaData.value(MediaMetaData.Resolution)
                        if (res && res.width > 0) parts.push(res.width + "×" + res.height)
                        return parts.join(" · ")
                    }
                }
            }
        }
    }
}
