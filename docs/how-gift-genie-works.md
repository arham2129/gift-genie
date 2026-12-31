# How Gift Genie answers a student

Think of the phone as the front desk. The laptop holds a reference shelf and a librarian’s index. The AI reader can check a passage, but it cannot approve a request or change a student record.

## What happens after Send?

```text
Student taps Send
  ├─ Personal question → Phone checks the linked or demo record
  └─ General question → USB connection → Laptop advisor
                                           ↓
                                Check degree and semester
                                           ↓
                                Find a matching Q&A entry
                                  ├─ Clear match → Quote the source
                                  ├─ Needs reading → Check the passage
                                  └─ No safe match → Ask for details or refer
                                           ↓
                     Phone displays the answer and source or next step
```

1. The phone checks whether it can answer from the student's own record. A personal calculation stays on the phone. In the demo, that record is a sample.
2. For a general academic question, the phone can include the program, intake and current semester. A USB forwarding rule called **adb reverse** lets the phone reach the advisor running on the laptop. The mirror simply shows the phone screen.
3. The librarian checks the degree and the requested semester. A fifth-semester student can ask about the second semester. The current semester helps interpret “this semester”. Some older sources lack intake dates, so the displayed intake does not guarantee that a policy applies to that year.
4. The index compares both meaning and words. MiniLM is the small model that helps find similar questions. A specific degree, semester and credit-load request can also find an entry directly.
5. A clear match can go straight back. For some other matches, Qwen, the local AI reader, reads the passage. Only a matching quote is accepted from the reader. Gift Genie can use the original text or decline when evidence is insufficient.
6. The phone makes course lists easier to read and shows a source or a next step. A draft for an advisor is a preview. It does not send itself.

## Where things live

| Folder | What it holds and why | What to do |
|---|---|---|
| data | Private questions, original documents, downloaded models and the search index. The manifest is a fingerprint to check everyone has the same files. | Touch only the approved input area using its guide |
| docs | Walkthroughs and instructions | View |
| outputs | Private review reports, including possible errors | View |
| logs | Private troubleshooting records | View only if diagnosing a problem |
| tools | The Windows starter panel | Use the Desktop shortcut, leave files alone |
| scripts | Tasks for setup, checking data and refreshing the index | Leave alone |
| requirements | Lists of software needed by the laptop | Leave alone |
| lib | Phone screens and the rules for showing replies | Leave alone |
| android, web | Instructions for running on Android or in a browser | Leave alone |
| assets, fonts, shaders | Sample material, lettering and visual effects | Leave alone |
| api | The laptop's front door for questions | Leave alone |
| app | Rules for answering or asking for help | Leave alone |
| rag | The search index and local reader | Leave alone |
| backend | Separate campus services and the future university connection | Leave alone |
| test, tests | Checks for the phone and laptop respectively | Leave alone |
| .vscode, .impeccable | Developer workspace and design settings | Leave alone |

Start with the root README.md. For an authorized dataset update, follow data/json_dataset/README.md and check the fingerprint after restarting. Generated build, environment and cache folders need no attention.

## Connecting the real university

The provider in backend/university.py describes the student information a campus service should return. The phone already knows how to request it at /advisor/me. Once the university authorizes access and verifies student identities, a connector can supply those same fields behind that address without rebuilding the phone screens.
