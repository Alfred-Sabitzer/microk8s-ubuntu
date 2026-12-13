package main

import (
	"encoding/json"
	"log"
	"os"

	"github.com/alfred/microk8s-ubuntu/applications/webhook/shared/shared"
)

type Config struct {
	SMTPHost string `json:"smtp_host"`
	SMTPPort string `json:"smtp_port"`
	SMTPTo 	 string `json:"smtp_to"`
	SMTPFrom string `json:"smtp_from"`
	SMTPPass string `json:"smtp_pass"`

	Subject string `json:"subject"`
	Body    string `json:"body"`

	RecipientPublicKeyPath string `json:"recipient_public_key_path"`
	SenderPublicKeyPath    string `json:"sender_public_key_path"`
	SenderPrivateKeyPath   string `json:"sender_private_key_path"`
	SenderPrivateKeyPass   string `json:"sender_private_key_pass"`
}

var cfg Config

// ------------------------------------------------------------
// Configuration
// ------------------------------------------------------------

func loadConfig() {
	configPath := os.Getenv("CONFIG_FILE")
	if configPath == "" {
		configPath = "./secrets/config.json"
	}

	data, err := os.ReadFile(configPath)
	if err != nil {
		log.Fatalf("Read config: %v", err)
	}

	if err := json.Unmarshal(data, &cfg); err != nil {
		log.Fatalf("Parse config: %v", err)
	}


	required := map[string]string{
		"smtp_host":                 cfg.SMTPHost,
		"smtp_port":                 cfg.SMTPPort,
		"smtp_from":                 cfg.SMTPFrom,
		"smtp_pass":                 cfg.SMTPPass,
		"smtp_to":                   cfg.SMTPTo,
		"subject":                   cfg.Subject,
		"recipient_public_key_path": cfg.RecipientPublicKeyPath,
		"sender_public_key_path":    cfg.SenderPublicKeyPath,
		"sender_private_key_path":   cfg.SenderPrivateKeyPath,
		"sender_private_key_pass":   cfg.SenderPrivateKeyPass,
	}

	for name, value := range required {
		if value == "" {
			log.Fatalf("Missing configuration value: %s", name)
		}
	}

	if cfg.SMTPPort == "" {
		cfg.SMTPPort = "587"
	}

	cfg.Subject = "Das ist eine verschlüsselte E-Mail"
	cfg.Body = "Dies ist der Inhalt der verschlüsselten E-Mail.\n\nMit freundlichen Grüßen,\nIhr Team"

}


// ------------------------------------------------------------
// Main
// ------------------------------------------------------------

func main() {
	loadConfig()

	if err := shared.SendEncryptedMail(cfg); err != nil {
		log.Fatalf("Mail failed: %v", err)
	}

	log.Println("Encrypted and signed email sent successfully")
}