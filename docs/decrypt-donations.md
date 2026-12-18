[Overview](../README.md) | [Run locally](run-locally.md) | [Study preparation](study-preparation.md) | [Deploy on server](deploy-on-server.md) | **Decrypt donations**

# 4. Decrypt donations

After data collection is complete, create a study folder on **your computer** outside ChatDashboard. Download the encrypted `.rds` files from the server’s `Donations/` folder into it.

Replace the three example paths below with the paths to the [encryption script](../tools/encryption.R), your [study’s private key](study-preparation.md#24-generate-the-study-keys) and the folder containing the downloaded donations. On Windows, use forward slashes, for example `"C:/Users/Alex/MyStudy/Donations"`. You can run this code from any R working directory.

```r
# The encryption script in your local ChatDashboard folder
helper <- "~/ChatDashboard/tools/encryption.R"

# The private key you generated in step 2.4
private_key <- "~/Researcher_Keypair/researcher.private.pem"

# The folder containing this study's encrypted .rds files
downloads <- "~/MyStudy/Donations"

# Decrypt all donations into a separate Decrypted folder
stopifnot(file.exists(helper), file.exists(private_key), dir.exists(downloads))
source(helper)
decrypt_donations(downloads, private_key)
```

Each file in `Decrypted/` keeps its original name and contains one R data frame. The encrypted originals remain unchanged. Use separate folders for each study.

**Check the summary.** The number of newly decrypted and verified existing files should add up to the number of donations you downloaded. R lists any failed files and continues with the remaining donations.

You can rerun the same code after an interruption. R counts a file as **Already decrypted** only if it matches the decrypted donation byte for byte. If a file differs, move that copy out of `Decrypted/` and rerun the code. The helper never overwrites existing files.

You can open a default donation directly in [WhatsR](https://github.com/gesiscss/WhatsR/blob/master/guides/data-donations.md). Check the [data dictionary](study-preparation.md#data-dictionary) for the column names used in your study. Older files with names such as `Timestamp` and `Sender_anonymized` keep their original names.

---

[← Deploy on server](deploy-on-server.md)
