package webhook

import (
	"bytes"
	"encoding/json"
	"fmt"
	"log"
	"mime/multipart"
	"net/http"
	"net/smtp"
	"net/textproto"
	"os"
	"strings"
	"time"
	"crypto/tls"
	"mime"
	"net"
	"net/mail"

	"github.com/ProtonMail/gopenpgp/v2/helper"
	"github.com/prometheus/client_golang/prometheus"
	"github.com/prometheus/client_golang/prometheus/promauto"
	"github.com/prometheus/client_golang/prometheus/promhttp"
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
	// Set default values for the configuration
	cfg = Config{
		ListenAddr:     "127.0.0.1:8080",
		SmtpPort:       "587",
	}

	configPath := getEnv("CONFIG_FILE", "./webhook-secrets/webhook.json")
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
		{"smtp_port", cfg.SmtpPort},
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

func smtpTLSConfig() *tls.Config {
	return &tls.Config{
		ServerName: cfg.SmtpHost,
		MinVersion: tls.VersionTLS12,
	}
}

func connectSMTP() (*smtp.Client, error) {
	addr := net.JoinHostPort(cfg.SmtpHost, cfg.SmtpPort)

	switch cfg.SmtpPort {

	case "465":
		// Implicit TLS
		conn, err := tls.Dial(
			"tcp",
			addr,
			smtpTLSConfig(),
		)
		if err != nil {
			return nil, fmt.Errorf("TLS dial failed: %w", err)
		}

		client, err := smtp.NewClient(conn, cfg.SmtpHost)
		if err != nil {
			conn.Close()
			return nil, fmt.Errorf("SMTP client failed: %w", err)
		}

		log.Println("SMTP connected using implicit TLS")
		return client, nil

	case "587":
		// SMTP + STARTTLS
		client, err := smtp.Dial(addr)
		if err != nil {
			return nil, fmt.Errorf("SMTP dial failed: %w", err)
		}

		ok, _ := client.Extension("STARTTLS")
		if !ok {
			client.Close()
			return nil, fmt.Errorf("SMTP server does not support STARTTLS")
		}

		if err := client.StartTLS(smtpTLSConfig()); err != nil {
			client.Close()
			return nil, fmt.Errorf("STARTTLS failed: %w", err)
		}

		log.Println("SMTP connected using STARTTLS")
		return client, nil

	default:
		return nil, fmt.Errorf(
			"unsupported SMTP port %s (use 465 or 587)",
			cfg.SmtpPort,
		)
	}
}

func sendMail() error {
	from, err := mail.ParseAddress(cfg.SmtpUser)
	if err != nil {
		return fmt.Errorf("invalid sender address: %w", err)
	}

	to, err := mail.ParseAddress(cfg.Recipient)
	if err != nil {
		return fmt.Errorf("invalid recipient address: %w", err)
	}

	client, err := connectSMTP()
	if err != nil {
		return err
	}
	defer client.Close()

	// Authenticate only after TLS is established.
	auth := smtp.PlainAuth(
		"",
		cfg.SmtpUser,
		cfg.SmtpPass,
		cfg.SmtpHost,
	)

	if err := client.Auth(auth); err != nil {
		return fmt.Errorf("SMTP authentication failed: %w", err)
	}

	log.Println("SMTP authentication successful")

	if err := client.Mail(from.Address); err != nil {
		return fmt.Errorf("MAIL FROM failed: %w", err)
	}

	if err := client.Rcpt(to.Address); err != nil {
		return fmt.Errorf("RCPT TO failed: %w", err)
	}

	writer, err := client.Data()
	if err != nil {
		return fmt.Errorf("SMTP DATA failed: %w", err)
	}

	subject := mime.QEncoding.Encode("UTF-8", "Das ist ein Test")

	message := fmt.Sprintf(
		"From: %s\r\n"+
			"To: %s\r\n"+
			"Subject: %s\r\n"+
			"Date: %s\r\n"+
			"MIME-Version: 1.0\r\n"+
			"Content-Type: text/plain; charset=UTF-8\r\n"+
			"Content-Transfer-Encoding: 8bit\r\n"+
			"\r\n"+
			"Das ist ein Test.\r\n",
		from.Address,
		to.Address,
		subject,
		time.Now().Format(time.RFC1123Z),
	)

	if _, err := writer.Write([]byte(message)); err != nil {
		writer.Close()
		return fmt.Errorf("writing message failed: %w", err)
	}

	if err := writer.Close(); err != nil {
		return fmt.Errorf("sending message failed: %w", err)
	}

	if err := client.Quit(); err != nil {
		return fmt.Errorf("SMTP QUIT failed: %w", err)
	}

	log.Println("Email successfully sent")
	return nil
}

func main() {
	loadConfig()

	// Operational endpoints
	http.HandleFunc("/healthz", healthzHandler)
	http.Handle("/metrics", promhttp.Handler())

	// Alertmanager webhook endpoints
	http.HandleFunc("/webhook/nextcloud", nextcloudHandler)
	http.HandleFunc("/webhook/email", emailHandler)
	http.HandleFunc("/webhook/duplicati", duplicatiHandler)
	http.HandleFunc("/webhook/test", TestHandler)

	log.Printf("Starting webhook server on %s...", cfg.ListenAddr)
	log.Fatal(http.ListenAndServe(cfg.ListenAddr, nil))
}

// --- HEALTH CHECK HANDLER ---
func healthzHandler(w http.ResponseWriter, r *http.Request) {
	// Verify that both PGP key files are accessible
	if _, err := os.Stat(cfg.PublicKeyPath); err != nil {
		http.Error(w, "Public PGP key unreadable", http.StatusServiceUnavailable)
		return
	}
	if _, err := os.Stat(cfg.PrivateKeyPath); err != nil {
		http.Error(w, "Private PGP key unreadable", http.StatusServiceUnavailable)
		return
	}
	w.WriteHeader(http.StatusOK)
	w.Write([]byte("ok\n"))
}

// --- NEXTCLOUD TALK HANDLER ---
func nextcloudHandler(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "Method not allowed", http.StatusMethodNotAllowed)
		return
	}

	var payload AlertmanagerPayload
	if err := json.NewDecoder(r.Body).Decode(&payload); err != nil {
		webhooksTotal.WithLabelValues("nextcloud", "bad_request").Inc()
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}

	var sb strings.Builder
	sb.WriteString(fmt.Sprintf("🚨 **[%s] Critical System Alert**\n", strings.ToUpper(payload.Status)))
	for _, alert := range payload.Alerts {
		name := alert.Labels["alertname"]
		instance := alert.Labels["instance"]
		summary := alert.Annotations["summary"]
		sb.WriteString(fmt.Sprintf("- **%s** on `%s`: %s\n", name, instance, summary))
	}

	if err := sendToNextcloud(sb.String()); err != nil {
		log.Printf("Nextcloud error: %v", err)
		webhooksTotal.WithLabelValues("nextcloud", "error").Inc()
		http.Error(w, "Failed to send to Nextcloud", http.StatusInternalServerError)
		return
	}

	webhooksTotal.WithLabelValues("nextcloud", "success").Inc()
	w.WriteHeader(http.StatusOK)
}

func sendToNextcloud(message string) error {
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


// --- EMAIL & SIGNED PGP/MIME HANDLER ---
func emailHandler(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "Method not allowed", http.StatusMethodNotAllowed)
		return
	}

	var payload AlertmanagerPayload
	if err := json.NewDecoder(r.Body).Decode(&payload); err != nil {
		webhooksTotal.WithLabelValues("email", "bad_request").Inc()
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}

	// log.Printf("EmailHandler called with payload: %v", payload)

	status := strings.ToUpper(payload.Status)
	alertname := payload.CommonLabels["alertname"]
	severity := payload.CommonLabels["severity"]

	// 1. Build inner MIME part
	var innerMIME strings.Builder

	subject := fmt.Sprintf("[%s] [%s] %s", status, strings.ToUpper(severity), alertname)
	innerMIME.WriteString("Content-Type: multipart/mixed; boundary=\"mpm\"; charset=\"UTF-8\";\r\n")
	innerMIME.WriteString(" protected-headers=\"v1\"; hp=\"cipher\"\r\n")
	innerMIME.WriteString("MIME-Version: 1.0\r\n")
	innerMIME.WriteString("Content-Language: de-AT\r\n")
	innerMIME.WriteString(fmt.Sprintf("To: %s\r\n",cfg.Recipient))
	innerMIME.WriteString(fmt.Sprintf("From: %s\r\n",cfg.SmtpUser))
	innerMIME.WriteString(fmt.Sprintf("Date: %s\r\n",time.Now().Format(time.RFC1123Z)))
	innerMIME.WriteString(fmt.Sprintf("Subject: %s\r\n", subject))
	innerMIME.WriteString("\r\n")
	innerMIME.WriteString("--mpm\r\n")
	innerMIME.WriteString("Content-Type: multipart/mixed; boundary=\"mpm2\"\r\n")
	innerMIME.WriteString("\r\n")
	innerMIME.WriteString("--mpm2\r\n")
	innerMIME.WriteString("Content-Type: text/plain; charset=\"UTF-8\"\r\n")
	innerMIME.WriteString("Content-Transfer-Encoding: 8bit\r\n\r\n")
	innerMIME.WriteString(fmt.Sprintf("Status:   %s\r\n", status))
	innerMIME.WriteString(fmt.Sprintf("Severity: %s\r\n", severity))
	innerMIME.WriteString(fmt.Sprintf("Alert:    %s\r\n", alertname))
	innerMIME.WriteString(strings.Repeat("-", 40))
	innerMIME.WriteString("\r\n")

	for _, alert := range payload.Alerts {
		innerMIME.WriteString(fmt.Sprintf("Instance: %s\r\n", alert.Labels["instance"]))
		innerMIME.WriteString(fmt.Sprintf("StartsAt: %s\r\n", alert.StartsAt))
		innerMIME.WriteString(fmt.Sprintf("Details:  %s\r\n", alert.Annotations["description"]))
		innerMIME.WriteString(strings.Repeat("-", 40))
		innerMIME.WriteString("\r\n")
	}

	innerMIME.WriteString("\r\n")
	innerMIME.WriteString("--mpm2--\r\n")
	innerMIME.WriteString("\r\n")
	innerMIME.WriteString("--mpm--\r\n")

	// log.Printf("EmailHandler has Inner MIME: %v", innerMIME.String())
	// os.WriteFile("debug_raw_email.eml", []byte(innerMIME.String()), 0644)

	// 2. Read recipient public key & server private key
	pubKeyBytes, err := os.ReadFile(cfg.PublicKeyPath)
	if err != nil {
		log.Printf("Failed to read public key: %v", err)
		webhooksTotal.WithLabelValues("email", "error").Inc()
		http.Error(w, "Internal encryption error", http.StatusInternalServerError)
		return
	}

	privKeyBytes, err := os.ReadFile(cfg.PrivateKeyPath)
	if err != nil {
		log.Printf("Failed to read private key: %v", err)
		webhooksTotal.WithLabelValues("email", "error").Inc()
		http.Error(w, "Internal signing error", http.StatusInternalServerError)
		return
	}

	// 3. Sign with server private key AND encrypt with recipient public key
	encryptedSignedMIME, err := helper.EncryptSignMessageArmored(
		string(pubKeyBytes),
		string(privKeyBytes),
		[]byte(cfg.PrivateKeyPass),
		innerMIME.String(),
	)
	if err != nil {
		log.Printf("PGP encrypt+sign failed: %v", err)
		webhooksTotal.WithLabelValues("email", "error").Inc()
		http.Error(w, "Encryption/Signing failed", http.StatusInternalServerError)
		return
	}


	// log.Printf("EmailHandler encrypted: %v", encryptedSignedMIME)

	// 4. Send as RFC 3156 PGP/MIME email
	if err := sendPGPMimeEmail(encryptedSignedMIME); err != nil {
		log.Printf("SMTP error: %v", err)
		webhooksTotal.WithLabelValues("email", "error").Inc()
		http.Error(w, "Failed to send email", http.StatusInternalServerError)
		return
	}

	webhooksTotal.WithLabelValues("email", "success").Inc()
	w.WriteHeader(http.StatusOK)
}

// --- DUPLICATI HANDLER ---
type duplicatiExtra struct {
	OperationName             string  `json:"OperationName"`
	BackupName                string  `json:"backup-name"`
	BackupID                  string  `json:"backup-id"`
	MachineID                 string  `json:"machine-id"`
	MachineName               string  `json:"machine-name"`
	OperatingSystem           string  `json:"operating-system"`
	InstallationType           string  `json:"installation-type"`
	EntryAssembly              string  `json:"entry-assembly"`
	DestinationType            string  `json:"destination-type"`
	NextScheduledRun           *string `json:"next-scheduled-run"`
	UpdateChannel              string  `json:"update-channel"`
	OperatingSystemDetailed    string  `json:"operating-system-detailed"`
	DestinationHostSuffix      *string `json:"destination-host-suffix"`
}

type duplicatiPayload struct {
	Extra duplicatiExtra `json:"Extra"`
}

// --- EMAIL & SIGNED PGP/MIME HANDLER for DUPLICATI ---
func duplicatiHandler(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "Method not allowed", http.StatusMethodNotAllowed)
		return
	}

	var payload json.RawMessage
	if err := json.NewDecoder(r.Body).Decode(&payload); err != nil {
		webhooksTotal.WithLabelValues("email", "bad_request").Inc()
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}
	var prettyJSON bytes.Buffer
	if err := json.Indent(&prettyJSON, payload, "", "  "); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}
	// log.Printf("duplicatiHandler called with payload:\n%s", prettyJSON.String())

	var duplicatipayload duplicatiPayload

	if err := json.Unmarshal(payload, &duplicatipayload); err != nil {
		log.Printf("JSON parse error: %v", err)
		return
	}

	log.Printf("Backup Name: %s", duplicatipayload.Extra.BackupName)
	log.Printf("Machine: %s", duplicatipayload.Extra.MachineName)
	log.Printf("Backup ID: %s", duplicatipayload.Extra.BackupID)
	log.Printf("Operation: %s", duplicatipayload.Extra.OperationName)
	
	// 1. Build inner MIME part
	var innerMIME strings.Builder

	subject := fmt.Sprintf("Duplicati Backup Report for %s %s %s", duplicatipayload.Extra.BackupName, duplicatipayload.Extra.MachineName, duplicatipayload.Extra.OperationName)
	innerMIME.WriteString("Content-Type: multipart/mixed; boundary=\"mpm\"; charset=\"UTF-8\";\r\n")
	innerMIME.WriteString(" protected-headers=\"v1\"; hp=\"cipher\"\r\n")
	innerMIME.WriteString("MIME-Version: 1.0\r\n")
	innerMIME.WriteString("Content-Language: de-AT\r\n")
	innerMIME.WriteString(fmt.Sprintf("To: %s\r\n",cfg.Recipient))
	innerMIME.WriteString(fmt.Sprintf("From: %s\r\n",cfg.SmtpUser))
	innerMIME.WriteString(fmt.Sprintf("Date: %s\r\n",time.Now().Format(time.RFC1123Z)))
	innerMIME.WriteString(fmt.Sprintf("Subject: %s\r\n", subject))
	innerMIME.WriteString("\r\n")
	innerMIME.WriteString("--mpm\r\n")
	innerMIME.WriteString("Content-Type: multipart/mixed; boundary=\"mpm2\"\r\n")
	innerMIME.WriteString("\r\n")
	innerMIME.WriteString("--mpm2\r\n")
	innerMIME.WriteString("Content-Type: text/plain; charset=\"UTF-8\"\r\n")
	innerMIME.WriteString("Content-Transfer-Encoding: 8bit\r\n\r\n")
	innerMIME.WriteString("\r\nJSON Payload:\r\n\r\n")
	innerMIME.WriteString(strings.Repeat("-", 40))
	innerMIME.WriteString("\r\n")
	innerMIME.WriteString(fmt.Sprintf("%s\r\n", prettyJSON.String()))
	innerMIME.WriteString(strings.Repeat("-", 40))
	innerMIME.WriteString("\r\n")
	innerMIME.WriteString("\r\n")
	innerMIME.WriteString("--mpm2--\r\n")
	innerMIME.WriteString("\r\n")
	innerMIME.WriteString("--mpm--\r\n")

	// 2. Read recipient public key & server private key
	pubKeyBytes, err := os.ReadFile(cfg.PublicKeyPath)
	if err != nil {
		log.Printf("Failed to read public key: %v", err)
		webhooksTotal.WithLabelValues("email", "error").Inc()
		http.Error(w, "Internal encryption error", http.StatusInternalServerError)
		return
	}

	log.Printf("Private Key Path: %s", cfg.PrivateKeyPath)
	privKeyBytes, err := os.ReadFile(cfg.PrivateKeyPath)
	if err != nil {
		log.Printf("Failed to read private key: %v", err)
		webhooksTotal.WithLabelValues("email", "error").Inc()
		http.Error(w, "Internal signing error", http.StatusInternalServerError)
		return
	}

	// 3. Sign with server private key AND encrypt with recipient public key
	encryptedSignedMIME, err := helper.EncryptSignMessageArmored(
		string(pubKeyBytes),
		string(privKeyBytes),
		[]byte(cfg.PrivateKeyPass),
		innerMIME.String(),
	)
	if err != nil {
		log.Printf("PGP encrypt+sign failed: %v", err)
		webhooksTotal.WithLabelValues("email", "error").Inc()
		http.Error(w, "Encryption/Signing failed", http.StatusInternalServerError)
		return
	}

	// 4. Send as RFC 3156 PGP/MIME email
	if err := sendPGPMimeEmail(encryptedSignedMIME); err != nil {
		log.Printf("SMTP error: %v", err)
		webhooksTotal.WithLabelValues("email", "error").Inc()
		http.Error(w, "Failed to send email", http.StatusInternalServerError)
		return
	}

	webhooksTotal.WithLabelValues("email", "success").Inc()
	w.WriteHeader(http.StatusOK)
}

func sendPGPMimeEmail(encryptedArmoredBlock string) error {
	var body bytes.Buffer
	writer := multipart.NewWriter(&body)

	// log.Printf("PgpMimeEmail with encrypted message: %v", encryptedArmoredBlock)

	headers := fmt.Sprintf(
		"To: %s\r\n"+
			"From: %s\r\n"+
			"Subject: [...]\r\n"+
			"Date: %s\r\n"+
			"MIME-Version: 1.0\r\n"+
			"Content-Type: multipart/encrypted; protocol=\"application/pgp-encrypted\";protected-headers=\"v1\"; boundary=\"%s\"\r\n"+
			"\r\n",
		cfg.Recipient, cfg.SmtpUser, time.Now().Format(time.RFC1123Z), writer.Boundary(),
	)

	part1Header := make(textproto.MIMEHeader)
	part1Header.Set("Content-Type", "application/pgp-encrypted")
	part1Header.Set("Content-Description", "PGP/MIME version identification")
	part1, err := writer.CreatePart(part1Header)
	if err != nil {
		return err
	}
	part1.Write([]byte("Version: 1\r\n"))

	part2Header := make(textproto.MIMEHeader)
	part2Header.Set("Content-Type", "application/octet-stream; name=\"encrypted.asc\"")
	part2Header.Set("Content-Description", "OpenPGP encrypted message")
	part2Header.Set("Content-Disposition", "inline; filename=\"encrypted.asc\"")
	part2, err := writer.CreatePart(part2Header)
	if err != nil {
		return err
	}
	part2.Write([]byte(encryptedArmoredBlock + "\r\n"))

	writer.Close()

	fullMessage := append([]byte(headers), body.Bytes()...)
	auth := smtp.PlainAuth("", cfg.SmtpUser, cfg.SmtpPass, cfg.SmtpHost)
	addr := fmt.Sprintf("%s:%s", cfg.SmtpHost, cfg.SmtpPort)

	// log.Printf("PgpMimeEmail full message: %v", string(fullMessage))
	// log.Printf("PgpMimeEmail address: %v", addr)
	// log.Printf("PgpMimeEmail auth: %v", auth)
	// log.Printf("PgpMimeEmail cfg.SmtpUser: %v", cfg.SmtpUser)
	// log.Printf("PgpMimeEmail cfg.Recipient: %v", cfg.Recipient)

	// os.WriteFile("debug_email.eml", fullMessage, 0644)

	return smtp.SendMail(addr, auth, cfg.SmtpUser, []string{cfg.Recipient}, fullMessage)
}

// --- TEST HANDLER ---
func TestHandler(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Error(w, "Method not allowed", http.StatusMethodNotAllowed)
		return
	}

	var payload json.RawMessage

	if err := json.NewDecoder(r.Body).Decode(&payload); err != nil {
		webhooksTotal.WithLabelValues("email", "bad_request").Inc()
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}

	var prettyJSON bytes.Buffer
	if err := json.Indent(&prettyJSON, payload, "", "  "); err != nil {
		http.Error(w, err.Error(), http.StatusBadRequest)
		return
	}

	log.Printf("TestHandler called with payload:\n%s", prettyJSON.String())

	w.WriteHeader(http.StatusOK)
}