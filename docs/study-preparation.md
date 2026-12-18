[Overview](../README.md) | [Run locally](run-locally.md) | **Study preparation** | [Deploy on server](deploy-on-server.md) | [Decrypt donations](decrypt-donations.md)

# 2. Study preparation

To give participants a web address where they can donate, you need a server that hosts ChatDashboard. The free, open-source [Shiny Server](https://shiny.posit.co/r/articles/share/shiny-server/#host-a-directory-of-applications) is sufficient. We recommend arranging hosting with your institution’s IT team. Ask for an HTTPS address and access to upload the app and download donations.

**On your computer**, make a clean copy of the [ChatDashboard folder you built locally](run-locally.md#13-download-and-build-chatdashboard) for your study. Set it as your R working directory. Keep personal passwords and the private key outside this folder and off the server.

## 2.1 Decide what participants can donate

Participants can review all 21 columns. By default, ChatDashboard preselects 12 for donation and excludes the other nine. Participants can donate as few as one eligible column. Clearing the selection disables donation until they select an eligible column again.

The [data dictionary](#data-dictionary) describes each column. In [app.R](../app.R), you can choose which columns participants see, which they can donate and which are preselected. If you plan to collect PII, explain what will leave the device and obtain consent. Check the participant instructions and confirmation screen against your settings.

Using the defaults? [Continue to display settings and language](#22-customize-display-settings-and-language).

### Data dictionary

Each decrypted donation is an R data frame, called `d` below. Each row represents one retained message or system notice. Use the first column to configure `app.R`. The second shows the names saved with the default settings. A dash means the column is excluded. Participants can deselect any of the 12 default columns.

**By default**, donations use the names from `WhatsR::parse_chat(anonymize = TRUE)`. For example, `d$Sender` contains pseudonyms. If you allow any of the nine original columns, all donations in that study use the names in the first column. In that case, `Sender` contains original names and `Sender_anon` contains pseudonyms. The names stay consistent even if participants omit one or both columns.

Edit participant labels in [DisplayText.csv](../Language/DisplayText.csv). The values on the right of `Colnames_ppt_display` in `app.R` apply only to participants’ personal selection downloads.

WhatsR uses `I()` to preserve list columns, so `class()` may report `AsIs`. Check `typeof()` for the underlying type. For example, in a default donation, `d$URL[[i]]` returns all domains in row `i`. Missing matches usually appear as `NA`. Media columns also use `I()` but hold one character value per row.

| Column in `app.R` | Default donation | R type | Contents |
| --- | --- | --- | --- |
| `DateTime` | `DateTime` | `POSIXct` | Message time interpreted in the selected export zone. The table displays `DD.MM.YYYY HH:MM:SS` in 24-hour time. Minute-only exports show `00` seconds. In R, use `format(d$DateTime, "%d.%m.%Y %H:%M:%S", tz = attr(d, "tz"))`. |
| `Sender` | — | character | Sender label from the export, which may be a name or phone number. System rows use `WhatsApp System Message`. |
| `Sender_anon` | `Sender` | factor | Each sender gets a pseudonym in order of first appearance. `Person_1` always refers to the same sender within a chat but can refer to someone else in a different chat. System labels remain unchanged. |
| `Message` | — | character | Parsed message or caption. May contain names, links and other personal text. System notices are stored separately. |
| `Flat` | — | character | Text cleaned for tokenization, with URLs and non-word characters removed. Names can remain. `NA` when no usable text remains. |
| `TokVec` | — | list | Lowercase word tokens in message order, including repetitions. A message without words can contain `NA`. |
| `URL` | — | list | Extracted URLs, potentially including paths, query parameters, identifiers and map coordinates. |
| `URL_anon` | `URL` | list | Lowercase domains without subdomains, paths, credentials, ports or queries. WhatsR uses the ICANN section of the Public Suffix List, so `alice.example.co.uk` becomes `example.co.uk` and `alice.github.io` becomes `github.io`. Invalid hosts, IP addresses and suffixes alone become `NA`. |
| `Media` | — | character | Exported filename or media placeholder. This column contains no attachment bytes. |
| `Media_anon` | `Media` | character | File extension such as `jpg` or `vcf`, or `Media omitted` when no extension is available. `NA` if no media was detected. |
| `Location` | — | character | Location text or map link, potentially including precise coordinates. `NA` if absent. |
| `Location_anon` | `Location` | character | Location entries containing an HTTP or HTTPS link become `Location shared`. Other location text, including live-location notices, is retained. |
| `Emoji` | `Emoji` | list | Recognized emoji in message order, including repeats. Rows without a match contain `NA`. |
| `EmojiDescriptions` | `EmojiDescriptions` | list | One WhatsR dictionary name per recognized emoji, matching `Emoji` in order. |
| `Smilies` | `Smilies` | list | Text emoticons such as `:-)`, separate from Unicode emoji. |
| `SystemMessage` | — | character | WhatsApp notices such as group membership changes. The text can include names or phone numbers of people who did not consent. Default donations exclude this column but keep the notice rows. Ordinary messages have `NA`. |
| `TokCount` | `TokCount` | numeric | Number of tokens in `TokVec`. Messages without countable words and system notices typically have `NA`. |
| `Mentions` | — | list | Participant tags such as `@Alex`. Excludes email addresses and group-wide tags. Empty cells contain `character(0)`. |
| `Mentions_anon` | `Mentions` | list | Tags matched to a sender pseudonym, e.g. `@Person_2`. Unresolved tags are dropped. No matches gives `character(0)`. |
| `TimeOrder` | `TimeOrder` | integer | Row positions in chronological sequence from `order(DateTime)` before exclusions. After exclusions, recompute with `order(d$DateTime)` if available. |
| `DisplayOrder` | `DisplayOrder` | integer | One-based row number in the parsed chat after any sender consent filter. Removing rows leaves gaps. |

### Attributes of the donated R data frame

Every donation includes the first six attributes. For example, `attr(d, "participant")` returns the study login ID.

| Attribute | R type | Contents |
| --- | --- | --- |
| `participant` | character | Study login ID, including an ID forwarded by a survey. Use this to link the donation to a survey record. |
| `donor` | character | Pseudonym the participant selected for themselves in this chat. |
| `tz` | character | Time zone selected when opening the export, e.g. `Europe/Berlin`. |
| `parsedAt` | `POSIXct` | Time the browser parsed the chat. The server records the save time separately in the filename. |
| `language` | character | WhatsR identifies the WhatsApp export format independently of the language people wrote in. It records a unique locale (`"de-DE"`), a shared language code (`"en"` for several English locales), or `NA_character_` when several languages match. Older donations may contain `"auto"` for an unresolved locale. |
| `detectedOS` | character | Phone platform inferred from the export format, `android` or `ios`. |
| `ambiguous_dates` | list | Only present when donated timestamps have an unresolved date order. `rows` gives their positions in the donated data frame, counting from 1 after exclusions. `assumed` gives the order WhatsR used and `alternative` gives the other possible order, e.g. `dmy` and `mdy`. |

The filename includes the study ID, server timestamp and a hash of the encrypted data.

### Other study settings in `app.R`

| Setting | Default and purpose |
| --- | --- |
| `default_timezone` | WhatsApp exports do not reliably record the time zone. ChatDashboard interprets message times in the selected zone, which defaults to `"Europe/Berlin"`. Participants can change it to match their phone’s setting at export. To set a different default, choose a name from `OlsonNames()` in R. |
| `consent_message` | `NA_character_` keeps all senders. An exact message keeps senders who posted it, plus system notices. If you enable donation of `SystemMessage`, the consent filter leaves names and phone numbers in those notices intact. |
| `donations` | `"Donations"` on the server |
| `donation_timeout` | After `60` seconds without confirmation, participants see a notice and their selection stays locked. A late confirmation opens the results. A confirmed failure allows another attempt. |
| `session_timeout` | `0` disables logout. Otherwise measured in minutes of Shiny inactivity. Browser analysis does not reset it. |
| `max_file_mib` | `50` MiB per TXT or ZIP and for the extracted transcript. Use one chat per ZIP. |
| `max_donation_mib` | `50` MiB of encrypted data |
| `enable_exit_questionnaire` | `FALSE`. If enabled, answers and IDs are saved in plaintext in the separate `ClosingReasons/` folder (set by `closing_reasons`), even in demo mode. |

For exports **with media**, increase `max_file_mib` in `app.R` if ZIP files exceed 50 MiB. Media attachments stay on the participant’s device. Increase `max_donation_mib` only if the encrypted selection itself exceeds the limit.

## 2.2 Customize display settings and language

Open [Language/DisplayText.csv](../Language/DisplayText.csv). Each row contains a piece of participant-facing text. Each language has its own column. Edit the study description, consent information, contact details and labels in the language you plan to use. Then choose the languages in `app.R`.

| Setting | What to enter |
| --- | --- |
| `landing_page_language` | Login page language. Use any code supported by `shinymanager`. Version 1.2.0 supports `de` (default here), `en`, `es`, `fr`, `pt-BR`, `pl`, `ja`, `el`, `id`, `zh-CN`, `no` and `it`. |
| `display_language` | Use the exact column heading in `Language/DisplayText.csv` for the instructions and column labels, such as `"German"` or `"English"`. |
| `datatable_language` | Uses `display_language` by default. Choose another language column in `Language/DisplayText.csv` to change only the table controls, such as search and pagination. |

**To add French**, for example, copy the English column in `Language/DisplayText.csv`, name the copy `French`, translate its text and set its `locale` row to `fr`. Keep each translation with its ID and key, and preserve placeholders and HTML. Set `landing_page_language <- "fr"` and `display_language <- "French"` in `app.R`. Calendar labels use the selected locale, then its base language if available, then English.

## 2.3 Choose one login method

**Do you want to link donations to survey responses?** Choose survey forwarding to carry the survey ID into each donation.

![With forwarding, survey ID P001 passes through the link and is saved as P001. With predefined credentials, the donation records username U057 and has no direct match to survey ID P001.](login-methods.png)

**Survey forwarding** lets your survey add the respondent’s ID to the link, for example `/?id=P001`. The participant signs in as `P001` with the shared study password. After decryption, match the survey’s ID column to `attr(d, "participant")` in each donation `d`.

**Predefined credentials** restrict access to accounts you create in advance. Each person uses an individual username and password. ChatDashboard ignores the survey ID in the link and saves the username instead. To link records, you must have assigned matching IDs or kept a separate mapping.

### Set up predefined credentials

Leave `use_forwarding <- FALSE` and set `credentials_file <- "Credentials/study-credentials.rds"` in `app.R`. Replace the sample IDs below, then run this once in your study folder.

Use short IDs such as `P001`. The ID portion of each donation filename can use up to 100 UTF-8 bytes. Accented letters can take more than one byte. At startup, ChatDashboard reports which rows contain IDs that are too long.

```r
# Use one unique study ID per participant
ids <- c("P001", "P002")

# Generate an independent password for each ID
passwords <- vapply(
  ids,
  function(id) openssl::base64_encode(openssl::rand_bytes(12)),
  character(1)
)

# Save the study accounts without overwriting an existing file
accounts <- data.frame(user = ids, password = passwords, admin = FALSE)
stopifnot(!file.exists("Credentials/study-credentials.rds"))
saveRDS(accounts, "Credentials/study-credentials.rds")

# View the logins and distribute each one privately
View(accounts)
```

### Set up survey forwarding

1. In your deployment copy of `app.R`, set `use_forwarding <- TRUE` and enter the shared study password in `forwarding_password`.
2. Set `forwarding_parameter` to the name your survey uses in the link. With the default `"id"`, the survey sends participant `P001` to `https://study.example/?id=P001`.
3. Show participants their ID and the shared password before redirecting them. Put only the ID in the link. Use 1–100 letters (A–Z, a–z), digits, underscores or hyphens for the ID.

ChatDashboard checks that the username matches the ID in the link and that the password is correct. It skips the credentials file, so anyone who knows the shared password can change the ID in the link and sign in under that ID.

### Optional admin dashboard

Monitoring is off by default. To enable it, set `enable_admin_dashboard <- TRUE` in your deployment copy of `app.R`. Choose a separate `admin_username` and `admin_password`. Sign in at the app's normal address with these credentials, even when participants use survey links.

The server saves one record per participant login in `Monitoring/`, starting **before consent**. Use study IDs and explain this logging to participants before sign-in. Each record includes connection times, the consent click, donation attempts and save results. The dashboard never records chat content, screen visits, chosen pseudonyms or participants' time zones.

After consent, the browser reports fixed codes without filenames, chat data or error messages. The error log under **Sessions** records unsupported file formats, empty or oversized files, parsing errors and cases where the consent filter leaves no participants. These do not count as donation attempts.

Errors preparing, encrypting, transferring or saving a confirmed donation count as failed attempts. A successful retry counts as a success and earlier errors stay visible. A session ending without a save or a reported error is incomplete. Closing the page, a crash and a lost connection can look the same.

Select **Refresh** to update the figures. The donation rate counts distinct participant IDs with a saved donation. Download any table as an R data frame or all tables together as a named list using **Download all tables**. Open either file with `readRDS()`.

The configuration history records the consent filter text, the browser’s WhatsR version and SHA-256 fingerprints of `Language/DisplayText.csv` and the active public key. If the dashboard lists unreadable monitoring files, the figures and downloads omit those records. Check the listed files on the server and refresh the dashboard before resetting statistics.

With monitoring enabled, the browser calculates a SHA-512 hash of the donated column names and values in row order before encryption. It sends this `SelectionHash` alongside the encrypted donation. Participant IDs, other data frame attributes and excluded rows and columns do not enter the calculation.

Each subsequent match counts as a duplicate across all participants in the current monitoring period. Donations without a selection hash have a blank duplicate status and are excluded from the percentage. Different chats can match if the selected values are identical.

**Save and reset statistics** starts a new monitoring period. Once all participant sessions have ended, confirm the reset. The server saves and verifies all eight tables for the full period, regardless of the chart dates. You can then download the archive. The archive and earlier login records remain in `Monitoring/`. Resetting leaves donations, questionnaire responses and study settings unchanged.

## 2.4 Generate the study keys

Use the R package `openssl` 3.0.0 or later. Run this once per study with a new key folder outside ChatDashboard.

```r
# Load the key helper and create the key pair in your home folder
source("tools/encryption.R")
public_key <- generate_keys("~/Researcher_Keypair")

# Place only the public key in the folder you will upload
dir.create("EncryptionKey", showWarnings = FALSE)
stopifnot(file.copy(public_key, "EncryptionKey"))
```

> [!WARNING]
> **If you lose the private key, you cannot recover the donations.** Keep `~/Researcher_Keypair/researcher.private.pem` on your computer and make a secure backup. Never upload it. Anyone with this file and the encrypted donations can decrypt them without a passphrase.

Now set `save_to_server <- TRUE` in `app.R`. ChatDashboard will use the public key you just copied to `EncryptionKey/researcher-public.pem`.

---

[← Run locally](run-locally.md) | [Deploy on server →](deploy-on-server.md)
