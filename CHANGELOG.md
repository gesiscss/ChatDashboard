# ChatDashboard changelog

## 18 December 2026

### Privacy and security

- **Local processing with webR.** WhatsR now runs in the participant’s browser. Participants can open a WhatsApp export, explore the chat and review their donation without uploading the original file to the study server.
- **Encryption before transfer.** Participants choose which rows and columns to share. Only after they confirm does the browser encrypt the donation using the researcher’s public key and send it to the study server.
- **The private key stays with the researcher.** The server stores encrypted donations. Researchers download the files and decrypt them locally in R. Only the public key is needed on the server.

### Other changes

- Participants can select the phone’s time zone at export. ChatDashboard uses it for the charts and saves it with the donation, even when timestamps are excluded.
- The mobile interface makes it easier to select columns. After a brief disconnection, participants can resume if the browser kept the page open and the same Shiny process is available.
- Researchers can enable an admin dashboard to monitor logins, consent and donation outcomes without recording chat content.
- Default donations use WhatsR 1.1.1 column names and can be opened directly in WhatsR after decryption.

[Overview](README.md) | [Study preparation](docs/study-preparation.md) | [Decrypt donations](docs/decrypt-donations.md)
