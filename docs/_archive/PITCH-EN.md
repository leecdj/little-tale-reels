# PITCH-EN — English talk track (product · build · automation)

> **성격:** 파생 문서 · 권위 없음(P2). 숫자의 진실은 인용된 파일이다.
> **용도:** 영어로 «내가 뭘 만들고 있는지»를 말해야 하는 자리 — 미팅·네트워킹·인터뷰·해외 커뮤니티.
> **쓰는 법:** 위에서부터 외우지 않는다. 상대가 물어본 칸만 읽는다.
> 원본: 제품 = `PRODUCT-BRIEF.md` · 시스템 = `SYSTEM-MAP.md` · 자동화 = `AUTOMATION.md` · 비용 = `COST.md`

---

## How to use this page

- Every block is **one question + one answer you can say out loud.**
- The **bold line** is the short answer. Say that first. Stop. Let them ask more.
- The lines under it are your backup. Use them only if they want more.
- All sentences are short on purpose. Short sentences are easier to say and easier to hear.

---

## 0. The 30-second version (learn this one by heart)

> "I build a service called **Little Tale**.
> Kids aged four to eight make their own storybook by talking to an AI.
> The child answers ten questions. The AI turns the answers into a picture book.
> Parents pay. Kids use it.
>
> Right now I have no audience. So I also built a **content factory** for marketing.
> It watches what works on YouTube, writes the post, draws the pictures, makes the video, and puts it in the publishing queue.
> One person plus AI. I only approve."

**If you only have ten seconds:**
> "Kids don't just read stories. They make them. I built the product, and I also built the AI factory that markets it."

---

# PART 1 — The product

### Q. What are you building?

> **"A web service where a young child makes their own storybook by talking to an AI."**

- The child is four to eight years old.
- The AI asks ten questions. Simple ones. "Who is the hero?" "Where does it happen?"
- The child answers in their own words.
- The AI turns those answers into a full picture book.
- The result is digital: a flipbook you read on screen, plus a PDF.
- There is no printed book. That keeps the price low and delivery instant.

### Q. Who is it for?

> **"The buyer and the user are different people. Parents pay. Children use it."**

- Parents make the decision and the payment.
- Children answer the questions and read the book.
- This matters a lot. All my marketing speaks to **parents**, never to kids.
- Kids don't scroll Instagram. Their parents do.

### Q. What makes it different?

> **"In most AI storybook services, the parent types the prompt. In mine, the child does the talking."**

- The one line I use for everything: **"From a child who reads stories, to a child who makes them."**
- I call it my North Star. Every decision gets tested against it.
- So I am not selling a book. I am selling **the experience of making one**.
- The book is the receipt. The making is the product.

### Q. How do you make money?

> **"One price, one purchase. About seven US dollars. No subscription."**

- The price is 9,900 Korean won.
- Free to try: the child can answer all ten questions for free.
- Then you see the cover and the first few pages for free.
- You pay to unlock the whole book.
- I need about **4.7 people out of 100 free users to pay** to break even.

### Q. Who are your competitors?

> **"Not other startups. My three real competitors are all bigger than me."**

1. **Free tools.** Google's Gemini Storybook makes something similar in five minutes, for free.
2. **Just buying a picture book.** A new one in Korea costs about 20,000 won. Real quality. Real paper.
3. **Doing nothing.** The library and YouTube are free.

Say this next, because it is the strongest part:
> "I can't win on the output. A free tool makes a similar book.
> So I don't sell the output. I sell the process — the child being the author.
> That is the one thing a prompt box does not give you."

### Q. Where are you now? (be honest — honesty lands better)

> **"The factory works. The audience is still small. The payment is still mock."**

- The company is registered. The Instagram account is live.
- Nine posts are out and measured.
- Payment is not wired to a real gateway yet.
- I have no ad budget. Everything is organic.

---

# PART 2 — What I built (the technical part)

### Q. So what did you actually build?

> **"Two things. The product itself, and a content factory that markets it."**

Most people are more surprised by the second one. So lead with this:

> "I'm one person. I can't post every day by hand.
> So I built a pipeline that takes a topic and gives back a finished Instagram post — text, pictures, video, voice, caption.
> I approve it at three points. That's my whole job in the loop."

### Q. What is the stack?

> **"It's deliberately boring. Bash, Python, ffmpeg, and a headless browser."**

| Piece | What I use |
|---|---|
| Glue | `bash` + `jq` + `curl` |
| Logic and checks | `python3` |
| Video and audio | `ffmpeg` |
| Rendering | HTML and CSS, screenshotted by **headless Chrome** |
| Schedule | local `cron` on a Mac |

Two lines that usually get a reaction:

> "There is no Node, no npm, no framework. There is no `package.json` in the repo."

> "To render a card, I don't use a design API. I write HTML, serve it locally, and take a screenshot with Chrome. The design system is just CSS. So my brand rules are literally CSS variables."

### Q. How does one post get made?

> **"Collect, analyse, plan, write, judge, draw, render, check, approve."**

Say it as a chain. It is easy to follow out loud:

```
YouTube data  →  what worked and why  →  pick a topic  →  write the copy
   →  a second AI judges the copy  →  generate the pictures  →  render to PNG
   →  automatic checks  →  I approve  →  into the publishing queue
```

- Each step is a **separate AI agent** with its own job. I have ten of them.
- That split is the point: **"If one agent writes and checks its own work, it always likes its own work."**
- So the writer writes. A different agent, the "referee", tries to break it.

### Q. And the video version?

> **"Same idea, but the expensive steps come last."**

```
pick a question a child really asks
   →  three story options  →  I choose one            (gate 0 — costs nothing)
   →  script and storyboard  →  I approve             (gate 1 — costs nothing)
   →  scene images                                     (about $X)
   →  five-second video clips                          (about $X)
   →  one voice take for the whole episode
   →  subtitles burned in, everything composed with ffmpeg
   →  I approve the finished video                     (gate 2)
```

The sentence to say here:
> **"The rule is: never spend money before a human has said yes. All the free steps happen first."**

### Q. How do you keep it looking like one brand?

> **"I separate what is fixed from what changes."**

- **Fixed:** two fonts, one accent colour, one highlight colour, the logo position, the last slide.
- **Changing:** the flow of the story, the background palette, which parent appears.
- If you fix everything, every post looks the same and people get bored.
- If you fix nothing, it stops looking like one account.
- Same for characters: I keep **reference sheets** for the child, the mum and the dad. Every image generation gets those sheets as input. So the same actors show up in every episode.

### Q. How do you stop the AI from quietly doing it wrong?

This is the part engineers like most. Take your time here.

> **"Failing is fine. Failing silently is the real enemy."**

- I have about **35 checker scripts**. They read the output, not the code.
- Example checks: Is the tone consistent? Is any line too long to fit the card? Are two slides the same type in a row? Does the video length match the voice?
- I have about **58 test files** for the scripts themselves.
- There is one checker that checks **the harness itself**. It looks for files that one script writes and nobody reads any more. That kind of break never throws an error. It just makes the output slowly wrong.
- One line worth repeating: **"Code that looks correct is not evidence. I open the PNG and look at it."**

### Q. Do you write down your decisions?

> **"Yes. Every hard decision becomes a small document with a number."**

- I have **103 decision records**. Each one says: what we decided, why, and what it replaces.
- Why: I work in many sessions with AI. Without written decisions, we redo the same argument every week.
- Rules live in files, not in chat. **"If it only exists in a conversation, the next session cannot inherit it."**

### Q. What was the hardest technical problem?

Pick one. Don't list all three.

**Option A — the voice.**
> "I generated each subtitle line as a separate audio call. Every call sounded like a different child. Almost an octave apart.
> The fix was structural, not clever: generate **one take for the whole episode**, then cut it into lines at the silences with ffmpeg.
> Consistency came from the structure, not from tuning."

**Option B — cost estimates.**
> "I planned seven images for seven cuts. I used twenty-eight.
> Now I multiply every estimate by four. That is a measured number, not a guess."

**Option C — many sessions, shared names.**
> "Two AI sessions rendered at the same time. They used the same port and the same temp file.
> One episode came out with another episode's ending card. Every check passed.
> Now every script separates by process ID and cleans up after itself."

---

# PART 3 — What is automated

### Q. What runs without you?

> **"Everything from research to a finished, checked draft."**

| Automatic | Notes |
|---|---|
| Collecting YouTube data | Official API. Topics, short-form, and research |
| Collecting comments | Real sentences from real parents. That is my writing material |
| Analysing what worked | Extracts the *why*, never copies the post |
| Choosing the topic | From measured demand, ranked by my own past results |
| Writing the copy and the caption | With tone and format rules enforced |
| Reviewing the copy | A separate agent, then automatic checks |
| Generating the pictures | Fixed character sheets, so the cast stays the same |
| Generating video clips and voice | Then composed with ffmpeg |
| Rendering the cards | HTML to PNG, then a 15-point layout checklist |
| Loading the publishing queue | Uploads media, schedules the slot |

### Q. Where do humans still step in?

> **"Three approvals, and the publish button. That's it."**

1. **Choose the direction.** Three concepts, I pick one. Costs nothing.
2. **Approve the script.** Before any image or clip is paid for.
3. **Approve the finished piece.** I can rewrite any line here, and only the changed lines are re-generated. No clip is re-made.

Plus one small manual job: I paste benchmark links. The system fetches and analyses them itself.

### Q. Why not automate publishing too?

> **"Because publishing is the one step you can't undo."**

- I can delete a post. I cannot delete the people who already saw it.
- Everything else is cheap to redo. So publishing is the **last** thing I will automate, not the first.
- Right now the system prepares everything and schedules it. A human presses publish.

### Q. How much does it cost to run?

> **"About one to two dollars per video. My cap is seventy dollars a month."**

- Images: about 7 cents each.
- One five-second video clip: about 34 cents.
- Rendering the cards: free. It's just a browser screenshot.
- If a month goes over budget, that week gets card posts only, no video.

### Q. How fast is it?

> **"A card post is a chat message and a few minutes. A video is longer, because I approve twice in the middle."**

- The bottleneck is not the machine. It is my two approvals.
- That is on purpose. Every gate sits at a point where changing my mind is still free.

---

# PART 4 — Results so far (say the real numbers)

> **"Nine posts published and measured. The best one got about N views and 15 follows."**

- The rest sit between roughly 150 and N views.
- So: one clear winner, a few middle, several small. That is a normal early curve.
- I now read that table **before** choosing the next topic. The winner's frame gets reused. The rest get dropped.
- What I don't have yet: enough data to prove any of my content theories. I keep a list of about eleven assumptions, and I mark them as unverified until my own numbers say otherwise.

Good closing line for this part:
> "I'd rather say 'not measured yet' than say a number I can't back up."

---

# PART 5 — Hard questions, and honest answers

**"Isn't this just AI slop?"**
> "That's the real risk. So the writing agent never approves itself. A separate agent tries to break it, and about 35 automated checks read the output. And I still look at every frame before it goes out."

**"Why would anyone pay when Google's version is free?"**
> "They might not. That's my biggest open question. My bet is that parents aren't buying a book file. They're buying the moment where their child says 'I made this.' The free tool gives you the file, not that moment."

**"Aren't you copying other creators?"**
> "I copy structure, never content. I'll borrow a hook type or the order of cuts. I never reuse a sentence, an image, or a clip. And I only fetch pages that are public and logged out. No fake accounts, no login scraping."

**"You're collecting data on kids?"**
> "No. No child faces, voices, or personal data. My marketing is aimed at parents only. That's a legal line, not a preference."

**"Why build all this alone instead of just posting?"**
> "Because I'd stop. One person cannot post every day for a year by hand. The factory is not about speed. It's about still being here in month six."

**"What would you do with more money?"**
> "Not ads. First I'd wire real payment, then measure the funnel. Right now I can't see which step leaks. Spending on traffic before that would just be buying noise."

---

# PART 6 — Phrase bank

### Say the plain thing

| Instead of | Say |
|---|---|
| "Card news" | "Instagram carousel post" or "a post you swipe through" |
| "Harness" | "the setup" or "the pipeline" |
| "Approval gate" | "a point where I say yes or no" |
| "Contract check" | "an automatic check" |
| "Retention" | "how far people watch" |
| "One-take voice" | "I record the whole episode in one go" |
| "Reference sheet" | "a character sheet, so the same kid shows up every time" |

### Sentences worth memorising

- "The buyer and the user are different people."
- "I don't sell the book. I sell the child making it."
- "Never spend money before a human says yes."
- "If one agent writes and checks its own work, it always likes its own work."
- "Failing is fine. Failing silently is the enemy."
- "Publishing is the only step you can't undo. So it's the last one I'll automate."
- "I'd rather say 'not measured yet' than make a number up."

### If you lose the thread

Three safe resets. Use any of them:
- "Let me back up. The product is one thing. The marketing system is another. Which one do you want?"
- "Short version: kids make their own storybook. I built the factory that markets it."
- "Can I show you instead? I have the videos on my phone."

---

## Numbers cheat sheet

| Thing | Number |
|---|---|
| Target age | 4 to 8 |
| Price | 9,900 won (about $7), one-time |
| Break-even conversion | 4.66% |
| Monthly content budget | $X cap |
| Cost per video | about $X raw · budget 3–4x with re-generations |
| Cost per image | about $X |
| Cost per 5-second clip | about $X |
| Posts published and measured | 9 |
| Best post | ~N views · 15 follows |
| Episodes built | 25 folders (13 carousel, 12 video) |
| AI agents | 10 |
| Scripts | 139 (plus 58 test files) |
| Automatic checkers | 35 |
| Written decisions | 103 |
| Team | 1 person + AI |
