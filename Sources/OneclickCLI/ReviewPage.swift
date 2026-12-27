import Foundation

/// A single offline document. Only the base64 payload varies with user input.
/// Keep the HTML, CSS and JS in the executable so a copied CLI works on its own.
enum ReviewPage {
    static func document(containing data: Data) -> String {
        #"""
        <!doctype html>
        <!--
        MIT License

        Copyright (c) 2026 OneclickAI contributors

        Permission is hereby granted, free of charge, to any person obtaining a copy
        of this software and associated documentation files (the "Software"), to deal
        in the Software without restriction, including without limitation the rights
        to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
        copies of the Software, and to permit persons to whom the Software is
        furnished to do so, subject to the following conditions:

        The above copyright notice and this permission notice shall be included in all
        copies or substantial portions of the Software.

        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
        IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
        FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
        AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
        LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
        OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
        SOFTWARE.
        -->
        <html lang="en" translate="no">
        <head>
          <meta charset="utf-8">
          <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'sha256-wzWc0iyFog5NAh2ndMTU5nVXBzW1WjrtHKex1ApttIc='; script-src 'sha256-unMyMWrsu+fhT65lQ748J0XSCvT8xU/s+G5aC5AdfuU='; base-uri 'none'; form-action 'none'">
          <meta name="viewport" content="width=device-width, initial-scale=1">
          <meta name="referrer" content="no-referrer">
          <meta name="format-detection" content="telephone=no, date=no, address=no, email=no">
          <meta name="color-scheme" content="light dark">
          <title>OneclickAI · Draft review</title>
          <link rel="icon" href="data:,">
          <style>\#(style)</style>
        </head>
        <body spellcheck="false">
          <p id="start">This file contains both drafts. Open it privately with JavaScript enabled.<br>
            <span lang="zh-Hans">本文件含两份完整草稿。请使用启用 JavaScript 的浏览器在本地打开，注意保密。</span></p>
          \#(interface)
          <template id="drafts">\#(data.base64EncodedString())</template>
          <script>\#(script)</script>
        </body>
        </html>
        """#
    }

    static let interface = #"""
          <svg xmlns="http://www.w3.org/2000/svg" width="0" height="0" class="symbols" aria-hidden="true">
            <symbol id="lock" viewBox="0 0 24 24"><rect x="4" y="10" width="16" height="12" rx="2"/><path d="M7 10V7a5 5 0 0 1 10 0v3m-5 5v2"/></symbol>
            <symbol id="flag" viewBox="0 0 24 24"><path d="M4 22V3c6-4 10 4 16 0l-3 5 3 5c-6 4-10-4-16 0"/></symbol>
            <symbol id="turn" viewBox="0 0 24 24"><path d="M8 4 2.5 9.5 8 15M3 9.5h11.25a5.25 5.25 0 0 1 0 10.5H12"/></symbol>
            <symbol id="download" viewBox="0 0 24 24"><path d="M3 14v5c0 1 .9 2 2 2h14a2 2 0 0 0 2-2v-5M12 2v13m-5-5 5 5 5-5"/></symbol>
            <symbol id="arrow" viewBox="0 0 24 24"><path d="M3 12h18m-6-6 6 6-6 6"/></symbol>
          </svg>
          <div id="app" hidden>
            <header>
              <h1>OneclickAI<span data-label="title"></span></h1>
              <button id="language"></button>
              <div class="history">
                <button id="undo" data-name="undo"><svg aria-hidden="true"><use href="#turn"/></svg></button>
                <button id="redo" data-name="redo"><svg aria-hidden="true"><use href="#turn"/></svg></button>
              </div>
              <button id="save" data-name="save" aria-keyshortcuts="Meta+S Control+S">
                <svg aria-hidden="true"><use href="#download"/></svg>
                <span class="wide" data-label="save"></span><span class="compact" data-label="shortSave"></span>
              </button>
            </header>
            <div class="privacy">
              <svg aria-hidden="true"><use href="#lock"/></svg>
              <span data-label="privacy"></span>
              <span id="receipt" role="status"></span>
            </div>
            <main>
              <section id="decisions" aria-labelledby="changes">
                <div class="heading">
                  <h2 id="changes"><span data-label="changes"></span> <span id="total"></span></h2>
                  <span class="applied compact"></span>
                </div>
                <p id="grouped" data-label="grouped" hidden></p>
                <p id="same" data-label="same" hidden></p>
                <div id="tools">
                  <div class="switch filters" role="group" data-name="filter">
                    <button id="all"></button>
                    <button id="flagged"><svg aria-hidden="true"><use href="#flag"/></svg><span></span></button>
                  </div>
                  <div class="bulk">
                    <button id="accept"></button>
                    <button id="reject" data-label="reject"></button>
                    <button id="keep" data-label="keep"></button>
                  </div>
                  <div id="warning" hidden>
                    <span id="count"></span>
                    <button id="next" data-label="next"></button>
                  </div>
                </div>
                <ol id="list" role="list" aria-labelledby="changes"></ol>
              </section>
              <section id="reader" data-name="reader">
                <div class="head">
                  <div class="switch" role="group" data-name="show">
                    <button data-view="final" data-label="final"></button>
                    <button data-view="original" data-label="original"></button>
                    <button data-view="revision" data-label="revision"></button>
                  </div>
                  <span class="applied wide"></span>
                </div>
                <div id="paper" role="region" tabindex="0"></div>
                <p id="reopen" data-label="split" hidden></p>
                <p class="key">
                  <button id="go-choice"><svg aria-hidden="true"><use href="#arrow"/></svg><bdi data-label="find"></bdi></button>
                  <span class="proposal" data-label="proposal"></span>
                  <span class="kept" data-label="kept"></span>
                </p>
              </section>
            </main>
            <p class="sr" id="status" role="status" aria-atomic="true"></p>
          </div>
          <template id="item">
            <li>
              <label><input type="checkbox" autocomplete="off"><span class="sr"></span></label>
              <button class="locate">
                <span class="line"></span>
                <bdi class="from"></bdi><svg aria-hidden="true"><use href="#arrow"/></svg><bdi class="to"></bdi>
                <svg class="flag" aria-hidden="true"><use href="#flag"/></svg>
              </button>
              <button class="conflict" hidden></button>
            </li>
          </template>
        """#
}
