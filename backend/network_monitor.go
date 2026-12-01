package main

import (
	"context"
	"log"
	"sync"

	"github.com/godbus/dbus/v5"
)

// NetworkType represents the active network connection category.
type NetworkType string

const (
	NetworkTypeWiFi   NetworkType = "wifi"
	NetworkTypeMobile NetworkType = "mobile"
	NetworkTypeNone   NetworkType = "none"
)

const (
	nmDest           = "org.freedesktop.NetworkManager"
	nmPath           = dbus.ObjectPath("/org/freedesktop/NetworkManager")
	nmIface          = "org.freedesktop.NetworkManager"
	dbusPropsIface   = "org.freedesktop.DBus.Properties"
	nmStateConnected = uint32(50) // NM_STATE_CONNECTED_LOCAL (50), SITE (60), GLOBAL (70)
	nmStateDisconn   = uint32(20) // NM_STATE_DISCONNECTED
)

// NetworkMonitor tracks connectivity on Ubuntu Desktop via NetworkManager when permitted,
// and cleanly falls back to Wi-Fi/Ethernet (unmetered online) mode when running under
// systemd-networkd, wired setups, or strict Snap confinement without NM D-Bus access.
type NetworkMonitor struct {
	mu        sync.RWMutex
	current   NetworkType
	sysConn   *dbus.Conn
	listeners []func(prev, curr NetworkType)
}

func NewNetworkMonitor() *NetworkMonitor {
	return &NetworkMonitor{
		current: NetworkTypeWiFi,
	}
}

func (nm *NetworkMonitor) CurrentType() NetworkType {
	nm.mu.RLock()
	defer nm.mu.RUnlock()
	return nm.current
}

func (nm *NetworkMonitor) IsOnline() bool {
	t := nm.CurrentType()
	return t == NetworkTypeWiFi || t == NetworkTypeMobile
}

func (nm *NetworkMonitor) IsWiFi() bool {
	return nm.CurrentType() == NetworkTypeWiFi
}

func (nm *NetworkMonitor) IsMobile() bool {
	return nm.CurrentType() == NetworkTypeMobile
}

func (nm *NetworkMonitor) OnChange(fn func(prev, curr NetworkType)) {
	nm.mu.Lock()
	defer nm.mu.Unlock()
	nm.listeners = append(nm.listeners, fn)
}

func (nm *NetworkMonitor) Start(ctx context.Context) error {
	if nm.startNetworkManager(ctx) {
		return nil
	}
	log.Printf("[network] NetworkManager D-Bus unavailable or restricted; using desktop online (Wi-Fi/Ethernet) mode")
	nm.setType(NetworkTypeWiFi)
	return nil
}

func (nm *NetworkMonitor) startNetworkManager(ctx context.Context) bool {
	conn, err := dbus.SystemBus()
	if err != nil {
		log.Printf("[network] system D-Bus unavailable (%v)", err)
		return false
	}
	nm.sysConn = conn

	if !nm.refreshNetworkManagerState() {
		return false
	}

	if err := conn.AddMatchSignal(
		dbus.WithMatchObjectPath(nmPath),
		dbus.WithMatchInterface(dbusPropsIface),
		dbus.WithMatchMember("PropertiesChanged"),
	); err != nil {
		log.Printf("[network] failed to subscribe to NetworkManager PropertiesChanged: %v", err)
		return true
	}

	sigCh := make(chan *dbus.Signal, 16)
	conn.Signal(sigCh)

	go func() {
		defer conn.RemoveSignal(sigCh)
		for {
			select {
			case <-ctx.Done():
				return
			case sig, ok := <-sigCh:
				if !ok {
					return
				}
				if sig.Path != nmPath {
					continue
				}
				if len(sig.Body) >= 2 {
					if iface, ok := sig.Body[0].(string); ok && iface == nmIface {
						if changed, ok := sig.Body[1].(map[string]dbus.Variant); ok {
							_, hasType := changed["PrimaryConnectionType"]
							_, hasState := changed["State"]
							if hasType || hasState {
								nm.refreshNetworkManagerState()
							}
						}
					}
				}
			}
		}
	}()

	log.Printf("[network] monitoring via org.freedesktop.NetworkManager (system D-Bus)")
	return true
}

func (nm *NetworkMonitor) refreshNetworkManagerState() bool {
	if nm.sysConn == nil {
		return false
	}
	obj := nm.sysConn.Object(nmDest, nmPath)

	stateVar, err := obj.GetProperty(nmIface + ".State")
	if err != nil {
		log.Printf("[network] NetworkManager.State inaccessible (%v)", err)
		return false
	}
	if st, ok := stateVar.Value().(uint32); ok {
		if st == nmStateDisconn || st < nmStateConnected {
			nm.setType(NetworkTypeNone)
			return true
		}
	}

	typeVar, err := obj.GetProperty(nmIface + ".PrimaryConnectionType")
	if err != nil {
		log.Printf("[network] PrimaryConnectionType inaccessible (%v); defaulting to Wi-Fi/Ethernet", err)
		nm.setType(NetworkTypeWiFi)
		return true
	}

	connType, _ := typeVar.Value().(string)
	nm.setType(mapNMConnectionType(connType))
	return true
}

func mapNMConnectionType(connType string) NetworkType {
	switch connType {
	case "gsm", "cdma", "bluetooth":
		return NetworkTypeMobile
	case "802-11-wireless", "802-3-ethernet", "bridge", "bond", "vlan", "tun", "tap", "wireguard", "vpn":
		return NetworkTypeWiFi
	default:
		// On Ubuntu Desktop, unmanaged Ethernet / systemd-networkd / custom interfaces
		// should be treated as unmetered (Wi-Fi/Ethernet) when NM reports connected.
		return NetworkTypeWiFi
	}
}

func (nm *NetworkMonitor) setType(next NetworkType) {
	nm.mu.Lock()
	prev := nm.current
	if prev == next {
		nm.mu.Unlock()
		return
	}
	nm.current = next
	listeners := append([]func(prev, curr NetworkType){}, nm.listeners...)
	nm.mu.Unlock()

	log.Printf("[network] connection type changed: %s -> %s", prev, next)
	for _, fn := range listeners {
		go fn(prev, next)
	}
}
