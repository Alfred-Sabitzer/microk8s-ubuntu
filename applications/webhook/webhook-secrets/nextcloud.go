package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"os"
	"strings"
	"time"

	"github.com/prometheus/client_golang/prometheus"
	"github.com/prometheus/client_golang/prometheus/promauto"
)

// --- PROMETHEUS METRICS ---
var (
	webhooksTotal = promauto.NewCounterVec(
		prometheus.CounterOpts{
			Name: "alertmanager_webhook_requests_total",
			Help: "Total number of processed Alertmanager webhook requests",
		},
		[]string{"channel", "status"},
	)
)

// Example webhook.json:
// {
//   "listen_addr": "127.0.0.1:8080",
//   "nc_url": "https://nextcloud.example.com",
//   "room_token": "replace-with-room-token",
//   "bot_secret": "replace-with-bot-secret",
//   "smtp_host": "smtp.example.com",
//   "smtp_port": "587",
//   "smtp_user": "alerts@example.com",
//   "smtp_pass": "replace-with-smtp-password",
//   "recipient": "ops@example.com",
//   "public_key_path": "/etc/alertmanager/admin_pubkey.asc",
//   "private_key_path": "/etc/alertmanager/server_privkey.asc",
//   "private_key_pass": "replace-with-private-key-passphrase"
// }

// --- CONFIGURATION STRUCT ---
type Config struct {
	ListenAddr     string `json:"listen_addr"`
	NcURL          string `json:"nc_url"`
	RoomToken      string `json:"room_token"`
	BotUser        string `json:"bot_user"` // NEU: Benutzername des Bots
	BotPass        string `json:"bot_pass"` // NEU: App-Passwort		
	SmtpHost       string `json:"smtp_host"`
	SmtpPort       string `json:"smtp_port"`
	SmtpUser       string `json:"smtp_user"`
	SmtpPass       string `json:"smtp_pass"`
	Recipient      string `json:"recipient"`
	PublicKeyPath  string `json:"public_key_path"`
	PrivateKeyPath string `json:"private_key_path"`
	PrivateKeyPass string `json:"private_key_pass"`
}

var cfg Config

func loadConfig() {
	cfg = Config{
		ListenAddr:     "127.0.0.1:8080",
		SmtpPort:       "587",
		PublicKeyPath:  "/etc/alertmanager/admin_pubkey.asc",
		PrivateKeyPath: "/etc/alertmanager/server_privkey.asc",
	}

	configPath := getEnv("CONFIG_FILE", "./webhook.json")
	data, err := os.ReadFile(configPath)
	if err != nil {
		log.Fatalf("Failed to read config file %s: %v", configPath, err)
	}
	if err := json.Unmarshal(data, &cfg); err != nil {
		log.Fatalf("Failed to parse config file %s: %v", configPath, err)
	}

	for _, field := range []struct{ name, value string }{
		{"listen_addr", cfg.ListenAddr},
		{"nc_url", cfg.NcURL},
		{"room_token", cfg.RoomToken},
		{"bot_user", cfg.BotUser},
		{"bot_pass", cfg.BotPass},
		{"smtp_host", cfg.SmtpHost},
		{"smtp_user", cfg.SmtpUser},
		{"smtp_pass", cfg.SmtpPass},
		{"recipient", cfg.Recipient},
		{"public_key_path", cfg.PublicKeyPath},
		{"private_key_path", cfg.PrivateKeyPath},
		{"private_key_pass", cfg.PrivateKeyPass},
	} {
		if field.value == "" {
			log.Fatalf("Missing required config value: %s", field.name)
		}
	}
}

func getEnv(key, fallback string) string {
	if val, ok := os.LookupEnv(key); ok && val != "" {
		return val
	}
	return fallback
}

// --- ALERTMANAGER PAYLOAD STRUCTS ---
type AlertmanagerPayload struct {
	Status       string            `json:"status"`
	CommonLabels map[string]string `json:"commonLabels"`
	Alerts       []Alert           `json:"alerts"`
}

type Alert struct {
	Status      string            `json:"status"`
	Labels      map[string]string `json:"labels"`
	Annotations map[string]string `json:"annotations"`
	StartsAt    string            `json:"startsAt"`
}

func main() {
	loadConfig()

	var sb strings.Builder
	sb.WriteString(fmt.Sprintf("🚨 **[%s] Critical System Alert**\n", strings.ToUpper("CRITICAL")))
	sb.WriteString(fmt.Sprintf("- **%s** on `%s`: %s\n", "Alfred", "Test", "Das ist ein Test"))
	if err := sendNextcloudMessage(sb.String()); err != nil {
		log.Fatalf("Failed to send Nextcloud message: %v", err)
	}
}

func sendNextcloudMessage(message string) error {
	// WICHTIG: /chat/ statt /bot/ und ohne /message am Ende!
	url := fmt.Sprintf("%s/ocs/v2.php/apps/spreed/api/v1/chat/%s", strings.TrimRight(cfg.NcURL, "/"), cfg.RoomToken)

	bodyBytes, err := json.Marshal(map[string]string{"message": message})
	if err != nil {
		return err
	}

	req, err := http.NewRequest(http.MethodPost, url, bytes.NewBuffer(bodyBytes))
	if err != nil {
		return err
	}

	// Authentifizierung über Benutzername & App-Passwort
	req.SetBasicAuth(cfg.BotUser, cfg.BotPass)
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "application/json")
	req.Header.Set("OCS-APIRequest", "true")

	client := &http.Client{Timeout: 10 * time.Second}
	resp, err := client.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()

	if resp.StatusCode >= 300 {
		return fmt.Errorf("unexpected status code: %d", resp.StatusCode)
	}
	return nil
}