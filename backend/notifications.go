package main

import (
	"log"
	"os"
	"path/filepath"
	"sync"

	"github.com/godbus/dbus/v5"
)

const (
	fdoNotifyBus   = "org.freedesktop.Notifications"
	fdoNotifyPath  = dbus.ObjectPath("/org/freedesktop/Notifications")
	fdoNotifyIface = "org.freedesktop.Notifications"
)

// DesktopNotifier sends native Ubuntu Desktop (GNOME / KDE / XDG) notifications
// via org.freedesktop.Notifications and updates dock badge counters via Unity LauncherEntry.
type DesktopNotifier struct {
	mu           sync.Mutex
	iconPath     string
	chatNotifIDs map[string]uint32
}

func NewDesktopNotifier() *DesktopNotifier {
	return &DesktopNotifier{
		iconPath:     resolveNotificationIcon(),
		chatNotifIDs: make(map[string]uint32),
	}
}

func resolveNotificationIcon() string {
	candidates := []string{}

	if snap := os.Getenv("SNAP"); snap != "" {
		candidates = append(candidates,
			filepath.Join(snap, "usr/share/icons/hicolor/256x256/apps/whatsut.png"),
			filepath.Join(snap, "meta/gui/whatsut.png"),
			filepath.Join(snap, "usr/share/icons/hicolor/scalable/apps/whatsut.svg"),
			filepath.Join(snap, "meta/gui/whatsut.svg"),
		)
	}

	if exe, err := os.Executable(); err == nil {
		exeDir := filepath.Dir(exe)
		candidates = append(candidates,
			filepath.Join(exeDir, "../share/icons/hicolor/256x256/apps/whatsut.png"),
			filepath.Join(exeDir, "../share/icons/hicolor/scalable/apps/whatsut.svg"),
			filepath.Join(exeDir, "assets/whatsut-256.png"),
			filepath.Join(exeDir, "../assets/whatsut-256.png"),
			filepath.Join(exeDir, "assets/logo.svg"),
		)
	}

	for _, c := range candidates {
		if st, err := os.Stat(c); err == nil && !st.IsDir() {
			return c
		}
	}
	return "whatsut"
}

// NotifyMessage posts a standard desktop notification for a message or emoji reaction.
func (n *DesktopNotifier) NotifyMessage(title, body, chatJID string, unreadTotal int) {
	n.sendNotification(title, body, chatJID, "im.received", 1, 6000)
	n.UpdateBadge(unreadTotal)
}

// NotifyCall posts an urgent desktop notification for an incoming voice call.
func (n *DesktopNotifier) NotifyCall(title, body, chatJID string, unreadTotal int) {
	n.sendNotification(title, body, chatJID, "call.incoming", 2, 15000)
	n.UpdateBadge(unreadTotal)
}

func (n *DesktopNotifier) sendNotification(title, body, chatJID, category string, urgency byte, timeoutMs int32) {
	conn, err := dbus.SessionBus()
	if err != nil {
		log.Printf("[notify] session D-Bus unavailable: %v", err)
		return
	}

	n.mu.Lock()
	replaceID := n.chatNotifIDs[chatJID]
	icon := n.iconPath
	n.mu.Unlock()

	hints := map[string]dbus.Variant{
		"desktop-entry": dbus.MakeVariant("whatsut"),
		"category":      dbus.MakeVariant(category),
		"urgency":       dbus.MakeVariant(urgency),
	}

	obj := conn.Object(fdoNotifyBus, fdoNotifyPath)
	var notifID uint32
	err = obj.Call(
		fdoNotifyIface+".Notify",
		0,
		"WhatsUT",
		replaceID,
		icon,
		title,
		body,
		[]string{},
		hints,
		timeoutMs,
	).Store(&notifID)
	if err != nil {
		log.Printf("[notify] org.freedesktop.Notifications.Notify failed: %v", err)
		return
	}

	if chatJID != "" && notifID > 0 {
		n.mu.Lock()
		n.chatNotifIDs[chatJID] = notifID
		n.mu.Unlock()
	}
}

// ClearChatNotification closes the active notification for chatJID and refreshes the dock badge.
func (n *DesktopNotifier) ClearChatNotification(chatJID string, unreadTotal int) {
	if chatJID != "" {
		n.mu.Lock()
		notifID := n.chatNotifIDs[chatJID]
		delete(n.chatNotifIDs, chatJID)
		n.mu.Unlock()

		if notifID > 0 {
			if conn, err := dbus.SessionBus(); err == nil {
				obj := conn.Object(fdoNotifyBus, fdoNotifyPath)
				_ = obj.Call(fdoNotifyIface+".CloseNotification", 0, notifID).Err
			}
		}
	}
	n.UpdateBadge(unreadTotal)
}

// UpdateBadge emits a Unity LauncherEntry signal supported by Ubuntu GNOME Dock and KDE Plasma.
func (n *DesktopNotifier) UpdateBadge(unreadTotal int) {
	if unreadTotal < 0 {
		unreadTotal = 0
	}
	conn, err := dbus.SessionBus()
	if err != nil {
		return
	}
	props := map[string]dbus.Variant{
		"count":         dbus.MakeVariant(int64(unreadTotal)),
		"count-visible": dbus.MakeVariant(unreadTotal > 0),
	}
	_ = conn.Emit(
		dbus.ObjectPath("/com/canonical/unity/launcherentry/whatsut"),
		"com.canonical.Unity.LauncherEntry.Update",
		"application://whatsut.desktop",
		props,
	)
}
