package main

import (
	"context"
	"fmt"
	"log"
	"os"
	"os/signal"
	"path/filepath"
	"syscall"
)

const appName = "whatsut"

func resolvePaths() (socketPath, configDir, dataDir, mediaDir string) {
	runtimeDir := os.Getenv("XDG_RUNTIME_DIR")
	if runtimeDir == "" {
		runtimeDir = fmt.Sprintf("/tmp/whatsut-%d", os.Getuid())
	}
	// In strict Snap confinement, $XDG_RUNTIME_DIR already resolves to /run/user/$UID/snap.whatsut,
	// so placing whatsut.sock directly inside $XDG_RUNTIME_DIR works in both Snap and native desktop runs.
	socketPath = filepath.Join(runtimeDir, "whatsut.sock")

	home, _ := os.UserHomeDir()
	xdgConfig := os.Getenv("XDG_CONFIG_HOME")
	if xdgConfig == "" {
		xdgConfig = filepath.Join(home, ".config")
	}
	xdgData := os.Getenv("XDG_DATA_HOME")
	if xdgData == "" {
		xdgData = filepath.Join(home, ".local", "share")
	}
	xdgCache := os.Getenv("XDG_CACHE_HOME")
	if xdgCache == "" {
		xdgCache = filepath.Join(home, ".cache")
	}

	if os.Getenv("SNAP") != "" {
		// Store config, SQLite DBs, and media cache in $SNAP_USER_COMMON so Snap revision
		// updates (x1 -> x2 -> ...) never make an open SQLite DB read-only or duplicate data.
		snapCommon := os.Getenv("SNAP_USER_COMMON")
		if snapCommon == "" {
			snapCommon = os.Getenv("SNAP_USER_DATA")
		}
		if snapCommon != "" {
			configDir = filepath.Join(snapCommon, "config")
			dataDir = filepath.Join(snapCommon, "data")
			mediaDir = filepath.Join(snapCommon, "media")
		} else {
			configDir = filepath.Join(xdgConfig, appName)
			dataDir = filepath.Join(xdgData, appName)
			mediaDir = filepath.Join(xdgCache, appName, "media")
		}
		return
	}

	configDir = filepath.Join(xdgConfig, appName)
	dataDir = filepath.Join(xdgData, appName)
	mediaDir = filepath.Join(xdgCache, appName, "media")
	return
}

func main() {
	log.SetFlags(log.LstdFlags | log.Lmicroseconds)
	log.Printf("[whatsut-daemon] starting (desktop/snap)...")

	socketPath, configDir, dataDir, mediaDir := resolvePaths()
	log.Printf("[whatsut-daemon] paths: socket=%s config=%s data=%s media=%s", socketPath, configDir, dataDir, mediaDir)

	for _, dir := range []string{configDir, dataDir, mediaDir} {
		if err := os.MkdirAll(dir, 0o700); err != nil {
			log.Fatalf("[whatsut-daemon] failed to create directory %s: %v", dir, err)
		}
	}

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	appDB, err := InitAppDB(filepath.Join(dataDir, "whatsut_app.db"))
	if err != nil {
		log.Fatalf("[whatsut-daemon] failed to initialize app DB: %v", err)
	}
	defer appDB.Close()

	netMon := NewNetworkMonitor()
	_ = netMon.Start(ctx)

	settingsPath := filepath.Join(configDir, "settings.json")
	mediaMgr, err := NewMediaManager(settingsPath, mediaDir, appDB, netMon)
	if err != nil {
		log.Fatalf("[whatsut-daemon] failed to initialize media manager: %v", err)
	}

	sessionDBPath := filepath.Join(dataDir, "whatsapp_session.db")
	waClient, err := NewWAClient(ctx, sessionDBPath, appDB, netMon, mediaMgr)
	if err != nil {
		log.Fatalf("[whatsut-daemon] failed to initialize WhatsApp client: %v", err)
	}
	defer waClient.Close()

	callMgr := NewCallManager(waClient, mediaMgr)
	waClient.SetCallManager(callMgr)

	ipcServer := NewIPCServer(socketPath, waClient, mediaMgr, callMgr, cancel)
	notifier := NewDesktopNotifier()

	// Wire notifications & cross-component callbacks
	mediaMgr.SetUpdateCallback(func(msg StoredMessage) {
		ipcServer.Broadcast("media_updated", msg)
	})

	waClient.SetRealtimeCallbacks(
		func(p ContactPresence) {
			ipcServer.Broadcast("presence_updated", p)
		},
		func(r ReceiptUpdate) {
			ipcServer.Broadcast("receipt_updated", r)
		},
		func(rx ReactionUpdate) {
			ipcServer.Broadcast("reaction_updated", rx)
		},
	)

	waClient.SetQRCallbacks(
		func(ev QRCodeEvent) {
			ipcServer.Broadcast("qr_code", ev)
		},
		func(reason string) {
			ipcServer.Broadcast("qr_timeout", map[string]string{"reason": reason})
		},
	)

	waClient.SetChatDeletedCallback(func(chatJID string) {
		ipcServer.Broadcast("chat_deleted", map[string]string{"jid": chatJID})
	})

	callMgr.SetCallbacks(
		func(st CallStateSnapshot) {
			ipcServer.Broadcast("call_state_changed", st)
		},
		func(title, body, chatJID string) {
			notifier.NotifyCall(title, body, chatJID, waClient.TotalUnreadCount())
		},
	)

	waClient.SetCallbacks(
		func(st DaemonStatus) {
			ipcServer.Broadcast("status_changed", st)
		},
		func(msg StoredMessage) {
			ipcServer.Broadcast("new_message", msg)
			ipcServer.Broadcast("chats_updated", map[string]string{"jid": msg.ChatJID})
			ipcServer.Broadcast("status_changed", waClient.Status())
		},
		func() {
			ipcServer.Broadcast("chats_updated", map[string]bool{"refresh": true})
			ipcServer.Broadcast("status_changed", waClient.Status())
		},
		func(chatJIDs []string) {
			ipcServer.Broadcast("history_synced", map[string]interface{}{"chat_jids": chatJIDs})
		},
		func(jid string) {
			ipcServer.Broadcast("pairing_success", map[string]string{"jid": jid})
		},
		func(errMsg string) {
			ipcServer.Broadcast("pairing_error", map[string]string{"message": errMsg})
		},
		func(title, body, chatJID string, unreadTotal int) {
			notifier.NotifyMessage(title, body, chatJID, unreadTotal)
		},
		func(chatJID string, unreadTotal int) {
			notifier.ClearChatNotification(chatJID, unreadTotal)
		},
		func(chatJID string) bool {
			return ipcServer.IsViewingChat(chatJID)
		},
	)

	netMon.OnChange(func(prev, curr NetworkType) {
		ipcServer.Broadcast("network_changed", map[string]string{
			"previous": string(prev),
			"current":  string(curr),
		})
		waClient.OnNetworkChanged(prev, curr)
	})

	if err := ipcServer.Start(ctx); err != nil {
		log.Fatalf("[whatsut-daemon] failed to start IPC server: %v", err)
	}

	notifier.UpdateBadge(waClient.TotalUnreadCount())
	waClient.Start()

	sigCh := make(chan os.Signal, 1)
	signal.Notify(sigCh, syscall.SIGINT, syscall.SIGTERM)

	select {
	case sig := <-sigCh:
		log.Printf("[whatsut-daemon] received signal %v, shutting down cleanly...", sig)
	case <-ctx.Done():
		log.Printf("[whatsut-daemon] shutdown requested via IPC, exiting cleanly...")
	}
	cancel()
}
