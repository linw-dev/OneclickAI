// Embedded in the standalone executable. Scripts/check_cli.py verifies the CSP hash.
extension ReviewPage {
    static let style = #"""
        * { box-sizing: border-box; }
        :root {
          color-scheme: light dark;
          --page: #eaf3fc;
          --panel: white;
          --ink: #071625;
          --dim: #455772;
          --rule: #b6c9df;
          --blue: #005bd4;
          --on-blue: white;
          --blue-hover: #034fb8;
          --focus: #073d88;
          --current: #e7f2ff;
          --amber: #9f5200;
          --error: #a6311a;
          --mint: #c9fcde;
          --sky: #c6e1ff;
          --gap: 1.16rem;
          background: var(--page);
          color: var(--ink);
          font: clamp(100%, min(1.5625vw, 2.345vh), 150%)/1.35 system-ui, Arial, sans-serif;
        }
        body, p, h1, h2, ol { margin: 0; }
        body { -webkit-text-size-adjust: 100%; letter-spacing: .012em; }
        [hidden] { display: none !important; }
        .sr, .symbols {
          position: absolute;
          width: 1px;
          height: 1px;
          overflow: hidden;
          clip-path: inset(50%);
          white-space: nowrap;
        }
        svg {
          width: 1.25em;
          height: 1.25em;
          fill: none;
          stroke: currentColor;
          stroke-width: 1.9;
          stroke-linecap: round;
          stroke-linejoin: round;
          flex: none;
        }
        button, label {
          display: inline-flex;
          justify-content: center;
          align-items: center;
          gap: .45em;
          background: transparent;
          font: inherit;
          letter-spacing: inherit;
          color: inherit;
          cursor: pointer;
          touch-action: manipulation;
          min-height: max(2.25rem, 40px);
          border: none;
          padding: 0;
        }
        button { border-radius: .42rem; }
        button, label, input { -webkit-tap-highlight-color: transparent; }
        button:disabled, [aria-disabled=true] { opacity: .46; cursor: default; }
        :focus-visible { outline: 3px solid var(--focus); outline-offset: 2px; z-index: 1; }
        #start { max-width: 34em; margin: 12vh auto; padding: 1.5em; }
        #app {
          container: review / inline-size;
          display: flex;
          flex-direction: column;
          height: 100vh;
          height: 100dvh;
          min-height: 33rem;
          max-width: 84rem;
          margin: auto;
          padding: .65rem 1rem 1.45rem;
        }
        header, .privacy, .history, .heading, .head, .bulk, .key, .key span, #warning {
          display: flex;
          align-items: center;
        }
        header { margin: 0 .7rem 0 var(--gap); gap: .75rem; }
        h1 { font-size: 1.65rem; font-weight: 800; letter-spacing: .005em; margin-right: auto; }
        h1 span, .history { border-left: 1px solid var(--rule); }
        h1 span {
          margin-left: 1.15em;
          padding-left: 1.05em;
          color: var(--dim);
          font-size: .84em;
          font-weight: 500;
        }
        #language { color: #294672; min-width: 3.1rem; padding: 0 .35rem; font-weight: 600; }
        .history { gap: .5rem; padding-left: .65rem; }
        .history button { width: max(2.85rem, 44px); font-size: 1.15rem; }
        #redo svg { transform: scaleX(-1); }
        #save, .switch [aria-pressed=true] {
          color: var(--on-blue);
          background: var(--blue);
          font-weight: 600;
        }
        #save { padding: .55rem 1rem; margin-left: .2rem; }
        .privacy {
          flex-wrap: wrap;
          gap: .3em .6em;
          color: var(--dim);
          margin: 1.05rem .75rem 1rem;
          font-size: .96rem;
        }
        #receipt { margin-left: auto; color: #105839; }
        #receipt[data-error] { color: var(--error); }
        main {
          display: grid;
          flex: 1;
          min-height: 0;
          grid-template-columns: minmax(21.75rem, 38%) 1fr;
          grid-template-rows: 100%;
          border: 1px solid #c5d7ec;
          border-radius: .82rem;
          background: var(--panel);
          box-shadow: 0 .15rem .7rem #183f711a;
        }
        section { display: flex; min-width: 0; min-height: 0; flex-direction: column; }
        #decisions { padding: .85rem .75rem .8rem; }
        #reader {
          border-left: 1px solid var(--rule);
          padding: 1.3rem var(--gap) 1.8rem;
        }
        .heading, .head, #warning { justify-content: space-between; flex-wrap: wrap; gap: .3em; }
        .heading, #tools, #same, #grouped { margin: 0 .3rem 0 .38rem; }
        h2 { font-size: 1.6rem; font-weight: 800; letter-spacing: .005em; }
        #total { margin-left: .35em; font-size: .9em; color: #596b86; font-weight: 600; }
        #same, #grouped { margin-top: .45rem; font-size: .9rem; color: var(--dim); }
        #tools { margin-top: .9rem; }
        .head { border-bottom: 1px solid var(--rule); padding-bottom: 1.1rem; }
        .switch {
          display: flex;
          border-radius: .52rem;
          box-shadow: inset 0 0 0 1px var(--rule);
          color: #304058;
        }
        .switch button { position: relative; flex: auto; padding: .25em .75em; border-radius: inherit; }
        .switch button + button::before, .bulk button + button::before {
          content: "";
          position: absolute;
          left: 0;
          height: 100%;
          border-left: 1px solid var(--rule);
        }
        .switch [aria-pressed=true]::before, .switch [aria-pressed=true] + button::before { display: none; }
        /* A browser minimum font can enlarge names independently of the viewport. */
        .switch:not(.filters) { flex-wrap: wrap; }
        .head .switch { width: min(100%, 19.75rem); }
        .filters button { flex: 1 1 50%; }
        #flagged svg, .flag { color: #c36400; }
        #flagged[aria-pressed=true] svg { color: inherit; }
        /* Wrap whole actions before splitting labels. Clip just the separator
           at the start of a new row and keep keyboard outlines inside. */
        .bulk {
          flex-wrap: wrap;
          gap: 0 .5em;
          padding: .3rem 0 .55rem;
          font-size: .92rem;
          color: var(--blue);
          overflow: clip;
        }
        .bulk button { flex: auto; text-wrap: balance; padding: 0 .25em; }
        .bulk button:focus-visible { outline-offset: -3px; }
        .bulk button + button { position: relative; }
        .bulk button + button::before { left: -.25em; height: 60%; }
        @media (forced-colors: none) {
          .bulk button[aria-disabled=true] { color: var(--dim); opacity: 1; }
        }
        #warning, .conflict { color: var(--amber); font-size: .9rem; }
        #warning { padding-bottom: .5em; }
        #moveNote, .related {
          display: flex;
          align-items: center;
          min-height: max(2.25rem, 40px);
          font-size: .9rem;
          color: var(--dim);
        }
        #moveNote { margin-bottom: .5em; }
        .related { grid-column: 2; overflow-wrap: anywhere; }
        #next, .conflict { font-weight: 600; text-decoration: underline; text-underline-offset: .18em; }
        #list, #paper { overflow: auto; }
        #list { list-style: none; border-top: 1px solid var(--rule); padding: 0; --choice-width: 3.44rem; }
        li {
          position: relative;
          display: grid;
          grid-template-columns: var(--choice-width) minmax(0, 1fr);
          padding-right: .35rem;
        }
        li + li { border-top: 1px solid #cad7e7; }
        li.current { background: var(--current); }
        /* Keep the indicator in place. Recreating it on each arrow key can
           force the browser to lay out the entire preview again. */
        li::before {
          content: "";
          position: absolute;
          inset: 0 auto 0 0;
          border-left: max(3px, .25rem) solid var(--blue);
        }
        li:not(.current)::before { visibility: hidden; }
        label { justify-content: start; padding-left: .6rem; }
        /* Keep the decision in reach when a label is taller than the list. */
        input {
          position: sticky;
          top: .45rem;
          bottom: .45rem;
          margin: 0;
          height: 1.34rem;
          width: 1.34rem;
          cursor: pointer;
          accent-color: var(--blue);
        }
        .locate {
          display: grid;
          grid-template-columns: 1fr 2.15rem 1fr 1.3rem;
          gap: .02rem .65rem;
          text-align: left;
          padding: .47rem 0 .62rem;
          font-size: 1.16rem;
          line-height: 1.28;
          min-height: 3.85rem;
        }
        .locate svg { width: 1.13rem; height: 1.13rem; }
        .line { grid-column: 1 / 4; font-size: .78em; color: var(--dim); }
        .from, .from + svg, .to { grid-row: 2; }
        .empty { color: var(--dim); font-style: italic; }
        .from, .to { align-self: start; min-width: 0; overflow-wrap: anywhere; white-space: pre-wrap; }
        li.accepted .to, li:not(.accepted) .from { font-weight: 700; }
        .from + svg { align-self: start; margin-top: .08em; color: var(--dim); }
        .flag { grid-column: 4; grid-row: 1 / 3; }
        .conflict { grid-column: 2; justify-self: start; text-align: left; }
        .locate:focus-visible, .conflict:focus-visible, #paper:focus-visible { outline-offset: -3px; }
        .applied, .key { color: var(--dim); }
        #reopen { font-size: .86rem; color: var(--dim); margin: .4rem 0; overflow-wrap: anywhere; }
        #paper {
          flex: 1;
          margin: 0 -.2rem;
          padding: 1.55rem .2rem .8rem;
          font-size: 1.38rem;
          line-height: 1.75;
          letter-spacing: .021em;
          white-space: pre-wrap;
          overflow-wrap: anywhere;
          unicode-bidi: plaintext;
          tab-size: 4;
          scroll-padding-block: 1.5em;
        }
        #paper.lengthy { font-kerning: none; letter-spacing: normal; }
        .line-probe { position: fixed; top: 0; visibility: hidden; white-space: pre; width: max-content; }
        /* These controls must stay in the selection. A real br would copy an extra LF. */
        #paper [data-lines] { font-size: 0; letter-spacing: 0; line-height: 0; }
        #paper [data-lines]::after { content: attr(data-lines); white-space: pre; }
        mark {
          cursor: pointer;
          color: inherit;
          border-radius: .14em;
          box-shadow: 0 0 0 .07em var(--fill);
          background: var(--fill);
        }
        mark:not(.long) {
          box-decoration-break: clone;
          -webkit-box-decoration-break: clone;
        }
        @media (hover: hover) {
          mark:not(.long, .current):hover { outline: 1px dotted var(--blue); outline-offset: .06em; }
        }
        mark.proposal, .proposal::before { --fill: var(--mint); }
        mark.kept, .kept::before { --fill: var(--sky); }
        mark.boundary::before { content: ""; display: inline-block; height: 1em; vertical-align: text-bottom; width: .15em; }
        mark.current { box-shadow: 0 0 0 .07em var(--fill), inset 0 -.13em var(--blue); }
        #paper:empty::before { content: attr(data-empty); color: var(--dim); font-style: italic; }
        .key { justify-content: flex-end; flex-wrap: wrap; gap: .3em 1.55em; font-size: .9rem; }
        #go-choice {
          color: var(--blue);
          font-weight: 600;
          gap: .28em;
          margin-right: auto;
          min-height: max(1.9em, 28px);
        }
        #go-choice svg { width: 1.12em; transform: rotate(180deg); }
        .key span { gap: .55em; }
        .key span::before {
          content: "";
          background: var(--fill);
          width: 1.32em;
          height: 1.12em;
          border-radius: .24em;
        }
        .compact { display: none; }
        @media (hover: hover) {
          button:not(:disabled, [aria-disabled=true], [aria-pressed=true], #save, .locate):hover {
            background: var(--hover, #ddecff);
          }
          li:not(.current):hover { background: var(--hover, #f1f7fe); }
          #save:hover { background: var(--blue-hover); }
        }
        @media (max-width: 55em) {
          :root { --gap: .68rem; font-size: 100%; }
          #app { padding: .25rem .5rem .6rem; min-height: 34rem; }
          .wide, h1 span { display: none; }
          .compact { display: inline; }
          header { margin: 0 .35rem; gap: .4rem; flex-wrap: wrap; justify-content: flex-end; }
          #language, #save { flex-shrink: 0; }
          h1 { font-size: 1.17rem; }
          #language { font-size: .9rem; min-width: 2.6rem; }
          .history { padding-left: .25rem; gap: 0; }
          .history button { width: 2.65rem; font-size: .97rem; }
          #save { font-size: .91rem; padding: .35rem .65rem; gap: .38em; border-radius: .38rem; min-height: 2.15rem; }
          .privacy { font-size: .82rem; margin: .35rem .4rem .75rem; letter-spacing: .005em; color: #1b2f48; }
          .privacy span:first-of-type { flex: auto; width: min-content; }
          #receipt { width: 100%; padding-left: 1.85em; }
          #receipt:empty { display: none; }
          main { display: flex; flex-direction: column; }
          /* Let a wrapped legend raise the minimum height before splitting space. */
          #reader { order: -1; flex: 0 0 42%; padding: .65rem var(--gap) 0; border: 0; }
          .head { padding-bottom: .48rem; }
          .switch { font-size: .9rem; border-radius: .38rem; }
          .switch button { min-height: 2.25rem; }
          .head .switch { width: 100%; }
          #paper { letter-spacing: .003em; font-size: 1.07rem; padding: .7rem .2rem; line-height: 1.43; }
          .key {
            justify-content: flex-start;
            border-bottom: 1px solid var(--rule);
            font-size: .76rem;
            padding: .35rem 0 .75rem;
          }
          #go-choice { margin-right: 0; margin-left: auto; order: 1; }
          #go-choice svg { transform: rotate(90deg); }
          #decisions { padding: .58rem .52rem .2rem; flex: auto; }
          .heading, #tools, #grouped, #same { margin: 0 .16rem; }
          h2 { font-size: 1.18rem; }
          .applied { font-size: .84rem; }
          #tools { margin-top: .64rem; }
          .filters { width: fit-content; min-width: min(14.5rem, 100%); max-width: 100%; font-size: .85rem; }
          .filters button { flex: auto; }
          .bulk { padding: .08rem 0 .2rem; font-size: .85rem; }
          #grouped { font-size: .82rem; }
          #list { --choice-width: 2.86rem; }
          label { padding-left: .65rem; }
          input { width: 1.18rem; height: 1.18rem; }
          /* Allow for the sticky checkbox and its outline during keyboard scrolling. */
          input:focus-visible { scroll-margin-block: 2rem; }
          .locate {
            font-size: .98rem;
            min-height: 3.25rem;
            /* Text zoom can enlarge both icon tracks and leave the revision at zero width. */
            grid-template-columns: minmax(0, min(6.5rem, 50% - 2rem)) 1.56rem minmax(0, 1fr) 1.2rem;
            gap: .14rem .45rem;
            padding: .42rem 0;
          }
        }
        /* A reordered task also has a related line. Give the list a little
           more room on portrait displays without changing ordinary reviews. */
        @media (max-width: 55em) and (height > 42em) and (width > 19em) {
          #decisions:has(.related) + #reader { flex-basis: 36%; }
        }
        /* A repeat click can land beside the paired line after the list scrolls.
           Use the actual column at every text size. Leave room near the
           text and the next choice so tapping either won't edit this one. */
        @media (19em < width <= 55em) and (height > 32em) {
          li:has(.related) label::before {
            content: "";
            position: absolute;
            inset: 0 auto 0 0;
            width: max(0px, var(--choice-width) - 20px);
          }
          li:has(.related):not(:last-child) label::before { bottom: 20px; }
        }
        @media (max-width: 55em) and (max-height: 42em) {
          #reader { flex-basis: 41.25%; }
          .locate { min-height: 3.13rem; padding: .36rem 0; }
          .head, .key { padding-bottom: .35rem; }
          #paper { font-size: 1rem; line-height: 1.36; padding: .56rem .2rem .1rem; }
          #tools { margin-top: .36rem; }
        }
        @media (max-width: 23em) {
          header { margin: 0; gap: .16rem; }
          h1 { font-size: 1.05rem; }
          #save svg { display: none; }
          #language, .history button { min-width: 2.22rem; width: auto; }
          .history button { width: 2.25rem; }
          .switch button { padding: .22em .4em; }
          .key { gap: .2em .9em; }
          .locate {
            grid-template-columns: minmax(0, 1fr) min(1.15rem, 20%) minmax(0, 1fr) min(1.18rem, 20%);
            column-gap: min(.45rem, 4%);
          }
          .locate svg { max-width: 100%; }
        }
        /* In the fixed-height layout, let larger controls grow the page.
           The two scroll panes contribute a floor, independent of draft length. */
        @media (width > 55em), (width > 19em) and (height > 32em) {
          main, section { min-height: min-content; }
          #list, #paper { contain: size; }
          #list { flex: 1; min-height: 6rem; min-height: max(6rem, 4.25lh); }
          #paper { min-height: 6rem; }
          #reader { flex-shrink: 1; }
        }
        @media (width > 55em) {
          header { flex-wrap: wrap; justify-content: flex-end; }
          header button { flex-shrink: 0; }

          /* Two columns fit the app's existing height floor. Avoid measuring the
             grid's intrinsic height on every change to a long draft. */
          @container review (width >= 42rem) {
            main { min-height: 0; }
          }

          /* Enlarging just the text can leave less room than the viewport suggests. */
          @container review (width < 42rem) {
            header { gap: .5rem; margin-inline: .35rem; }
            h1 { font-size: 1.32rem; }
            h1 span, header .wide, .applied.wide { display: none; }
            header .compact, .applied.compact { display: inline; }
            .history { gap: .15rem; padding-left: .35rem; }
            .history button { width: 2.55rem; }
            #save { padding-inline: .64rem; }
            main { display: flex; flex-direction: column; }
            #reader {
              order: -1;
              flex: 0 1 40%;
              padding: .8rem var(--gap);
              border-left: 0;
              border-bottom: 1px solid var(--rule);
            }
            #decisions { flex: auto; }
            .head { padding-bottom: .55rem; }
            .head .switch { width: 100%; }
            #paper { font-size: 1.2rem; line-height: 1.5; padding-block: .7rem; min-height: 8rem; }
            #list { min-height: 8rem; min-height: max(8rem, 4.25lh); }
            .key { padding-top: .4rem; }
            #go-choice svg { transform: rotate(90deg); }
          }
        }
        @media (max-width: 19em), (max-width: 55em) and (max-height: 32em) {
          #app { height: auto; min-height: 100vh; min-height: 100dvh; }
          #reader { flex-basis: auto; }
          #paper { flex: auto; min-height: 4rem; max-height: max(8rem, 42vh); }
          #list { max-height: max(12rem, 62vh); }
        }
        @media (max-width: 19em) {
          header { display: grid; grid-template-columns: 1fr auto; }
          .history { border: 0; padding: 0; }
          #language, #save { justify-self: end; }
          #language { min-width: 0; padding: 0; }
        }
        /* Zooming text alone leaves the viewport unchanged. Stack the two
           readings before the check box and icons consume the entire line. */
        @container review (width <= 18rem) {
          .switch { flex-wrap: wrap; }
          .switch button { flex: auto; }
          #list { --choice-width: 2rem; }
          label { align-items: flex-start; padding: .48rem 0 0 .32rem; }
          .locate {
            grid-template-columns: minmax(0, 1fr) 1.2rem;
            gap: .18rem;
          }
          .line { grid-column: 1; overflow-wrap: anywhere; }
          .flag { grid-column: 2; grid-row: 1; }
          .from, .to { grid-column: 1 / -1; }
          .from + svg { grid-row: 3; transform: rotate(90deg); }
          .to { grid-row: 4; }
        }
        @container review (width <= 14rem) {
          .switch button { flex: 1 0 100%; }
          .switch button + button::before { border-width: 0; }
          .bulk { align-items: start; flex-direction: column; gap: 0; }
          .bulk button { text-align: left; }
          .bulk button + button::before { display: none; }
          #warning, .conflict, .applied, h2, .switch { overflow-wrap: anywhere; }
        }
        @container review (width <= 11rem) {
          header { display: flex; gap: .15rem; margin: 0; }
          h1 { font-size: min(.92rem, 16cqi); overflow-wrap: anywhere; }
          .history { padding: 0; border: 0; }
          .history button { width: max(2rem, 44px); }
          .key, .head, .privacy { overflow-wrap: anywhere; }
          .switch button { padding-inline: .18rem; }
          #reader, #decisions { padding-inline: .25rem; }
          #flagged { flex-wrap: wrap; row-gap: .08em; }
          #save { margin: 0; padding: .35rem .45rem; }
          #language { font-size: .82rem; }
        }
        @container review (width < 7rem) {
          /* Give the readings room for a time like 15:00. */
          #changes { font-size: 1rem; }
          #list { --choice-width: 1.6rem; }
          li { padding-right: .1rem; }
          .locate { grid-template-columns: minmax(0, 1fr) 1rem; font-size: .92rem; }
          .locate .flag { width: 1rem; }
        }
        @media (prefers-color-scheme: dark) and (forced-colors: none) {
          :root {
            --page: #14181e;
            --panel: #1d2229;
            --ink: #e9edf4;
            --dim: #abb9cb;
            --rule: #45505f;
            --blue: #89beff;
            --on-blue: #0b2038;
            --blue-hover: #afd5ff;
            --hover: #293646;
            --focus: #c7e2ff;
            --current: #203751;
            --amber: #ffc275;
            --error: #ffad9d;
            --mint: #174c3a;
            --sky: #214877;
          }
          main { border-color: var(--rule); box-shadow: none; }
          li + li { border-color: var(--rule); }
          #language { color: var(--blue); }
          #total, .privacy { color: var(--dim); }
          #receipt, .switch { color: var(--ink); }
          #flagged svg, .flag, #reopen { color: var(--amber); }
          button:disabled, [aria-disabled=true] { opacity: .68; }
          .switch { box-shadow: inset 0 0 0 1px #768aa3; }
          .switch button:focus-visible { box-shadow: 0 0 0 2px var(--panel); }
          mark.proposal, .key .proposal::before { --line: solid #70dfaa; }
          mark.kept, .key .kept::before { --line: dashed var(--blue); }
          mark { border-bottom: .075em var(--line); }
          .key span::before { box-sizing: border-box; border-bottom: 2px var(--line); }
          mark.boundary::before { box-sizing: border-box; border-left: .15em var(--line); }
          mark.current { box-shadow: 0 0 0 .065em var(--focus); }
          @media (prefers-contrast: more) {
            :root { --dim: #ced9eb; --rule: #768aa3; }
          }
        }
        @media (forced-colors: active) {
          svg { forced-color-adjust: auto; }
          button:disabled, [aria-disabled=true] { color: GrayText; opacity: 1; }
          .switch, input, #save { border: 1px solid ButtonText; }
          [aria-pressed=true]:not(:focus-visible), .current { outline: 2px solid Highlight; outline-offset: -2px; }
          :focus-visible { outline: 3px dashed CanvasText; }
          .key span::before { display: none; }
          mark.proposal, .key .proposal { text-decoration: underline; }
          mark.kept, .key .kept { text-decoration: underline double; }
          mark.boundary::before { width: .42em; border-bottom: 1px solid currentColor; }
          mark.boundary.kept::before { border-bottom: 3px double currentColor; }
        }
        """#
}
