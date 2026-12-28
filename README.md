# working-tally-claude-license

- `tally_ledger_report.py`: TallyPrime से ledger statement निकालने वाली script
- `dm_agent/`: Instagram DM और WhatsApp का निजी एजेंट (नीचे)

# मेरा DM एजेंट

एक web page जिसमें आप लिखते हैं "Ramesh को WhatsApp पर बोलो कल 11 बजे आऊँगा" और वह भेज देता है।
Instagram DM और WhatsApp message आने पर Claude जवाब भी लिखता है।

- **नाम साफ़ मिला** तो सीधे भेजता है। एक से ज़्यादा लोग मिले, या नाम अधूरा हो, तो पहले पूछता है।
- **WhatsApp से भी चलता है:** खुद को message करें, `agent` से शुरू करके: `agent Ramesh को बोलो कल आऊँगा`।
  एक मिनट तक लग सकता है।
- **आने वाले message** पर हर channel की अपनी setting है: कुछ मत करो / लिखो और मुझसे पूछो / खुद भेजो।
  शुरू में Instagram "मुझसे पूछो" पर और WhatsApp "कुछ मत करो" पर है।
- Rate, शिकायत या जो बात आपकी जानकारी में नहीं लिखी, उस पर "खुद भेजो" में भी आपसे पूछता है।

## 1. WhatsApp के साथ चालू करें (अपने computer पर)

Python 3.11+ और Node.js 18+ चाहिए।

```bash
npm install -g whatsync
whatsync login                 # browser में अपने WhatSync account से Allow करें
pip install -r requirements.txt
cp .env.example .env           # ANTHROPIC_API_KEY और APP_PASSWORD भरें
python -m dm_agent
```

`http://localhost:8000` खोलें। API key: https://platform.claude.com (इसका खर्च अलग से लगता है)।

## 2. Instagram जोड़ें

Instagram account **Professional** (Business या Creator) होना चाहिए, और app को internet पर एक `https://` पता चाहिए (भाग 3)।

1. https://developers.facebook.com पर app बनाएँ और उसमें Instagram जोड़ें ("API setup with Instagram login")।
2. वहीं अपना account जोड़कर token बनाएँ। Permission: `instagram_business_basic`, `instagram_business_manage_messages`।
3. `.env` में भरें: `INSTAGRAM_TOKEN`, `INSTAGRAM_APP_SECRET` (उसी page का Instagram app secret; webhook पर 403 आए तो
   App settings > Basic वाला secret डालें), और `INSTAGRAM_VERIFY_TOKEN` (खुद सोचा हुआ शब्द)। App दोबारा चालू करें।
4. Webhook में पता `https://आपका-पता/webhook/instagram` और वही verify token डालें, `messages` field चालू करें,
   और अपने account के आगे webhook subscription on करें।
5. Instagram app में Settings > Messages > Connected tools में "Allow access to messages" on करें।
6. Meta app को Live करें। किसी दूसरे account से DM भेजकर जाँचें।

Meta का नियम: Instagram पर उसी को भेज सकते हैं जिसने पिछले 24 घंटे में आपको message किया हो।

## 3. हमेशा चालू रखें (server पर)

```bash
docker build -t dm-agent .
docker run -d --name dm-agent --restart unless-stopped --env-file .env -v dm-data:/data -p 127.0.0.1:8000:8000 dm-agent
docker exec -it dm-agent whatsync login --no-browser
```

आगे कोई HTTPS proxy (जैसे Caddy) लगाएँ। एक समय में एक ही जगह चलाएँ, वरना जवाब दो बार जा सकते हैं।

## ध्यान रखें

- WhatSync की रोज़ की भेजने की सीमा लागू रहती है। Bulk message के लिए यह नहीं बना है।
- Messages `dm_agent.db` में रहते हैं। Command देने पर हाल की chats की आखिरी line, और जवाब लिखते समय वह बातचीत, Claude API को जाती है।
- Groups नहीं पढ़ता, न उनमें भेजता है।

Test: `pip install pytest httpx && python -m pytest tests`
