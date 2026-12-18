# ChatDashboard

[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.11385674.svg)](https://doi.org/10.5281/zenodo.11385674)

**Overview** | [Run locally](docs/run-locally.md) | [Study preparation](docs/study-preparation.md) | [Deploy on server](docs/deploy-on-server.md) | [Decrypt donations](docs/decrypt-donations.md)

## Overview

ChatDashboard is a Shiny app for researchers who want to study WhatsApp conversations. Participants open a WhatsApp export (`.txt` or `.zip`) in their browser. [WhatsR](https://github.com/gesiscss/WhatsR) runs there using webR and turns the chat into a table with one row per message or system notice. The original export stays on the participant’s device. [See the privacy and security changes](CHANGELOG.md#privacy-and-security).

By default, ChatDashboard removes all chat columns flagged for personally identifiable information (PII) from the donation. Participants review their donation and choose which rows and columns to share.

- **Local demo** — Explore a sample chat and its charts on your computer. The demo saves no donations.
- **Study mode** — Participants use the app at a web address you provide. Once they confirm their selection, the browser encrypts it and sends it to your study server. You download and decrypt the donations on your computer.

If participants export chats **with media**, increase `max_file_mib` in [app.R](app.R) to fit the largest ZIP file you expect.

![Try the demo, adapt the settings, generate keys, upload the app, test it, run the study, download donations and decrypt them locally.](docs/study-steps.png)

## Citation

Please cite the original paper. ChatDashboard has since added browser processing, encryption before transfer and an updated interface.

Kohne, J., & Montag, C. (2024). [ChatDashboard: A Framework to collect, link, and process donated WhatsApp Chat Log Data](https://doi.org/10.3758/s13428-023-02276-1). *Behavior Research Methods, 56*, 3658–3684.

### BibTeX

```bibtex
@article{kohne2024chatdashboard,
  title={Chat{D}ashboard: {A} {F}ramework to collect, link, and process donated {W}hats{A}pp {C}hat {L}og {D}ata},
  author={Kohne, Julian and Montag, Christian},
  journal={Behavior Research Methods},
  volume={56},
  number={4},
  pages={3658--3684},
  year={2024},
  publisher={Springer},
  doi={10.3758/s13428-023-02276-1}
}
```

---

[Run locally →](docs/run-locally.md)
