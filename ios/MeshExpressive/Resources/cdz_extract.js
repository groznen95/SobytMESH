(function() {
    var NONCE = __NONCE__;
    var DOLLAR = String.fromCharCode(36);
    var ORIGIN = window.location.origin || 'https://uchebnik.mos.ru';

    function resolveUrl(u) {
        if (!u) return '';
        var s = String(u).trim();
        if (!s) return '';
        if (s.indexOf('data:') === 0 || s.indexOf('http://') === 0 || s.indexOf('https://') === 0) return s;
        if (s.indexOf('//') === 0) return window.location.protocol + s;
        if (s.charAt(0) === '/') return ORIGIN + s;
        return ORIGIN + '/' + s;
    }

    function stripHtml(raw) {
        if (raw === null || raw === undefined) return '';
        var str = String(raw);
        if (!str) return '';
        var div = document.createElement('div');
        div.innerHTML = str;

        var katexAnns = div.querySelectorAll('annotation[encoding="application/x-tex"]');
        for (var k = 0; k < katexAnns.length; k++) {
            var katexRoot = katexAnns[k].closest('.katex') || katexAnns[k].parentElement;
            var texVal = (katexAnns[k].textContent || '').trim();
            if (katexRoot && texVal) {
                katexRoot.replaceWith(document.createTextNode(' ' + DOLLAR + texVal + DOLLAR + ' '));
            }
        }

        var imgs = div.querySelectorAll('img');
        for (var i = 0; i < imgs.length; i++) {
            var alt = imgs[i].getAttribute('data-tex') || imgs[i].getAttribute('data-latex') || imgs[i].getAttribute('alt') || '';
            if (alt) {
                imgs[i].replaceWith(document.createTextNode(' ' + alt + ' '));
            }
        }
        return (div.innerText || div.textContent || '').replace(/\s+/g, ' ').trim();
    }

    var imageRegistry = [];
    var imageMap = {};
    function registerImage(rawUrl, taskNum) {
        var abs = resolveUrl(rawUrl);
        if (!abs) return '';
        if (!imageMap[abs]) {
            var idx = imageRegistry.length + 1;
            imageMap[abs] = { url: abs, index: idx, tag: 'Изображение ' + idx, tasks: [] };
            imageRegistry.push(imageMap[abs]);
        }
        if (taskNum !== undefined && taskNum !== null && imageMap[abs].tasks.indexOf(taskNum) === -1) {
            imageMap[abs].tasks.push(taskNum);
        }
        return imageMap[abs].tag;
    }

    function collectHtmlImages(rawHtml, taskNum, targetTags) {
        if (!rawHtml || String(rawHtml).indexOf('<img') === -1) return;
        var div = document.createElement('div');
        div.innerHTML = String(rawHtml);
        var imgs = div.querySelectorAll('img');
        for (var i = 0; i < imgs.length; i++) {
            var src = imgs[i].getAttribute('src');
            if (src && !imgs[i].getAttribute('data-tex') && !imgs[i].getAttribute('data-latex')) {
                var tag = registerImage(src, taskNum);
                if (tag && targetTags.indexOf(tag) === -1) targetTags.push(tag);
            }
        }
    }

    function extractContentBlocks(blocks, taskNum, targetTags) {
        if (!Array.isArray(blocks)) return '';
        var out = [];
        for (var i = 0; i < blocks.length; i++) {
            var b = blocks[i];
            if (!b) continue;
            var bType = b.type || '';
            if (bType === 'content/math' || (!bType && (b.tex || b.latex || b.formula))) {
                var tex = stripHtml(b.content || b.tex || b.latex || b.formula || '');
                if (tex) out.push(DOLLAR + tex + DOLLAR);
            } else if (bType === 'content/atomic' || b.atomic_type) {
                var aType = (b.atomic_type || 'file').toLowerCase();
                var mediaUrl = b.relative_url || b.url || b.file_url || b.preview_url || '';
                var desc = stripHtml(b.description || b.title || b.name || '');
                if (aType === 'image' && mediaUrl) {
                    var tag = registerImage(mediaUrl, taskNum);
                    if (tag && targetTags.indexOf(tag) === -1) targetTags.push(tag);
                    out.push('[' + tag + (desc ? ': ' + desc : '') + ']');
                } else if (desc) {
                    out.push('[' + aType + ': ' + desc + ']');
                }
            } else if (bType === 'content/table' && b.table) {
                out.push(formatTableObject(b.table, null, taskNum, targetTags).markdown);
            } else if (bType === 'content/link') {
                var lText = stripHtml(b.text || b.title || '');
                var lUrl = b.url || '';
                if (lText || lUrl) out.push((lText ? lText + ' ' : '') + lUrl);
            } else {
                var rawHtml = b.text || b.html || b.content || b.value || '';
                collectHtmlImages(rawHtml, taskNum, targetTags);
                var txt = stripHtml(rawHtml);
                if (txt) out.push(txt);
            }
        }
        return out.join(' ').trim();
    }

    function extractOptionRich(opt, taskNum, targetTags) {
        if (opt === null || opt === undefined) return { text: '', imageTag: '' };
        if (typeof opt === 'string' || typeof opt === 'number') {
            return { text: stripHtml(opt), imageTag: '' };
        }
        var parts = [];
        var imgTag = '';

        var rawText = opt.text || opt.label || opt.title || opt.value || opt.name || '';
        if (rawText) {
            collectHtmlImages(rawText, taskNum, targetTags);
            var cleaned = stripHtml(rawText);
            if (cleaned) parts.push(cleaned);
        }
        if (Array.isArray(opt.content) && opt.content.length > 0) {
            var cTxt = extractContentBlocks(opt.content, taskNum, targetTags);
            if (cTxt && parts.indexOf(cTxt) === -1) parts.push(cTxt);
        } else if (typeof opt.content === 'string') {
            collectHtmlImages(opt.content, taskNum, targetTags);
            var sc = stripHtml(opt.content);
            if (sc && parts.indexOf(sc) === -1) parts.push(sc);
        }
        if (opt.date_interval) {
            var di = opt.date_interval;
            var fromStr = formatDateItem(di.start || di.from || di);
            var toStr = di.end || di.to ? formatDateItem(di.end || di.to) : '';
            var dStr = toStr ? (fromStr + ' - ' + toStr) : fromStr;
            if (dStr) parts.push(dStr);
        }
        if (opt.atomic && opt.atomic.relative_url) {
            imgTag = registerImage(opt.atomic.relative_url, taskNum);
            if (imgTag && targetTags.indexOf(imgTag) === -1) targetTags.push(imgTag);
        }
        var directUrl = opt.relative_url || opt.preview_url || opt.file_url || opt.image_url || '';
        if (!imgTag && directUrl) {
            imgTag = registerImage(directUrl, taskNum);
            if (imgTag && targetTags.indexOf(imgTag) === -1) targetTags.push(imgTag);
        }
        if (Array.isArray(opt.files)) {
            for (var f = 0; f < opt.files.length; f++) {
                var fileObj = opt.files[f];
                if (fileObj && (fileObj.relative_url || fileObj.preview_url || fileObj.file_url)) {
                    var fTag = registerImage(fileObj.relative_url || fileObj.preview_url || fileObj.file_url, taskNum);
                    if (fTag && targetTags.indexOf(fTag) === -1) targetTags.push(fTag);
                    if (!imgTag) imgTag = fTag;
                }
            }
        }
        return { text: parts.join(' ').trim(), imageTag: imgTag };
    }

    function formatDateItem(d) {
        if (!d || typeof d !== 'object') return '';
        var chunks = [];
        if (d.day !== null && d.day !== undefined && d.day !== '') chunks.push(String(d.day).padStart(2, '0'));
        if (d.month !== null && d.month !== undefined && d.month !== '') chunks.push(String(d.month).padStart(2, '0'));
        if (d.year !== null && d.year !== undefined && d.year !== '') chunks.push(String(d.year) + (d.before_our_era ? ' до н.э.' : ''));
        return chunks.join('.');
    }

    function formatTableObject(table, cellTypes, taskNum, targetTags) {
        if (!table || typeof table !== 'object') return { rows: [], cellOptions: [], markdown: '' };
        var rowCount = table.rows || 0;
        var colCount = table.columns || 0;
        var cells = table.cells || {};
        var rowsOut = [];
        var cellOptionsOut = [];
        var mdLines = [];

        var rowKeys = Object.keys(cells).map(Number).sort(function(a, b) { return a - b; });
        if (rowCount === 0 && rowKeys.length > 0) rowCount = rowKeys[rowKeys.length - 1] + 1;

        for (var r = 0; r < rowCount; r++) {
            var rowCells = cells[r] || cells[String(r)] || {};
            var colKeys = Object.keys(rowCells).map(Number).sort(function(a, b) { return a - b; });
            var maxC = colCount || (colKeys.length > 0 ? colKeys[colKeys.length - 1] + 1 : 0);
            var rowArr = [];
            for (var c = 0; c < maxC; c++) {
                var cell = rowCells[c] || rowCells[String(c)];
                var cType = cellTypes && cellTypes[r] ? cellTypes[r][c] : '';
                var cellText = '';
                if (cell) {
                    if (Array.isArray(cell.content) && cell.content.length > 0) {
                        cellText = extractContentBlocks(cell.content, taskNum, targetTags);
                    }
                    var tVal = stripHtml(cell.text || cell.value || '');
                    if (tVal) cellText = cellText ? (cellText + ' ' + tVal) : tVal;
                    if (Array.isArray(cell.options) && cell.options.length > 0) {
                        var parsedOpts = cell.options.map(function(o) { return extractOptionRich(o, taskNum, targetTags); });
                        cellOptionsOut.push({ cell: '[' + (r + 1) + ':' + (c + 1) + ']', options: parsedOpts });
                        if (!cellText) cellText = '[Выбор в [' + (r + 1) + ':' + (c + 1) + ']]';
                    }
                }
                if (!cellText && cType === 'manual_input') {
                    cellText = '[Ввод ' + (r + 1) + ':' + (c + 1) + ']';
                }
                rowArr.push(cellText || '');
            }
            rowsOut.push(rowArr);
            mdLines.push('| ' + rowArr.map(function(v) { return v || '-'; }).join(' | ') + ' |');
        }
        return { rows: rowsOut, cellOptions: cellOptionsOut, markdown: mdLines.join('\n') };
    }

    function injectGapMarkers(rawText, answer, gapCounter) {
        var replaced = rawText;
        if (replaced.indexOf('%%') !== -1) {
            while (replaced.indexOf('%%') !== -1) {
                gapCounter.count++;
                replaced = replaced.replace('%%', '[Пропуск ' + gapCounter.count + ']');
            }
        }
        return replaced;
    }

    function extractQuestionText(task, num, targetTags) {
        var parts = [];
        var gapCounter = { count: 0 };
        var ans = task.answer || {};
        if (Array.isArray(task.question_elements)) {
            for (var i = 0; i < task.question_elements.length; i++) {
                var el = task.question_elements[i];
                if (!el) continue;
                var elType = el.type || '';
                if (elType === 'content/math') {
                    var mTex = stripHtml(el.content || el.tex || el.latex || el.formula || '');
                    if (mTex) parts.push(DOLLAR + mTex + DOLLAR);
                } else if (elType === 'content/atomic' || el.atomic_type) {
                    var aType = (el.atomic_type || 'file').toLowerCase();
                    var mediaUrl = el.relative_url || el.url || el.file_url || el.preview_url || '';
                    var desc = stripHtml(el.description || el.title || el.name || '');
                    if (aType === 'image' && mediaUrl) {
                        var tag = registerImage(mediaUrl, num);
                        if (tag && targetTags.indexOf(tag) === -1) targetTags.push(tag);
                        parts.push('[' + tag + (desc ? ': ' + desc : '') + ']');
                    } else if (desc) {
                        parts.push('[' + aType + ': ' + desc + ']');
                    }
                } else if (elType === 'content/table' && el.table) {
                    var md = formatTableObject(el.table, null, num, targetTags).markdown;
                    if (md) parts.push(md);
                } else if (elType === 'content/link') {
                    var lt = stripHtml(el.text || el.title || '');
                    var lu = el.url || '';
                    if (lt || lu) parts.push((lt ? lt + ' ' : '') + lu);
                } else {
                    var raw = el.text || el.html || el.value || '';
                    if (Array.isArray(el.content) && el.content.length > 0) {
                        var nested = extractContentBlocks(el.content, num, targetTags);
                        if (nested) parts.push(injectGapMarkers(nested, ans, gapCounter));
                    } else if (typeof el.content === 'string' && !raw) {
                        raw = el.content;
                    }
                    if (raw) {
                        collectHtmlImages(raw, num, targetTags);
                        var cleaned = stripHtml(raw);
                        if (cleaned) parts.push(injectGapMarkers(cleaned, ans, gapCounter));
                    }
                    var formula = el.tex || el.latex || el.formula || el.alt || '';
                    if (formula) {
                        var cf = stripHtml(formula);
                        if (cf && parts.indexOf(cf) === -1) parts.push(DOLLAR + cf + DOLLAR);
                    }
                }
            }
        }
        if (parts.length === 0) {
            var fbRaw = task.text || task.question || task.description || '';
            collectHtmlImages(fbRaw, num, targetTags);
            var fb = stripHtml(fbRaw);
            if (fb) parts.push(injectGapMarkers(fb, ans, gapCounter));
        }
        return parts.join('\n').trim();
    }

    function buildStructuredTask(t, idx, groupTitle) {
        var num = (t.taskNum !== undefined && t.taskNum !== null && String(t.taskNum).length > 0)
            ? String(t.taskNum)
            : ((t.task_order !== undefined && t.task_order !== null && Number(t.task_order) > 0)
                ? String(t.task_order)
                : String(idx + 1));
        var ans = t.answer || {};
        var aType = ans.type || t.answerType || '';
        var targetTags = [];

        var qText = extractQuestionText(t, num, targetTags);
        var item = {
            number: num,
            groupTitle: groupTitle || '',
            answerType: aType,
            text: qText
        };

        if (ans.text_input_rules) {
            item.inputRule = String(ans.text_input_rules);
        }

        if (ans.background_image) {
            var bgUrl = typeof ans.background_image === 'string'
                ? ans.background_image
                : (ans.background_image.relative_url || ans.background_image.url || ans.background_image.preview_url || '');
            if (bgUrl) {
                var bgTag = registerImage(bgUrl, num);
                if (bgTag && targetTags.indexOf(bgTag) === -1) targetTags.push(bgTag);
            }
        }

        var rawOpts = Array.isArray(ans.options) ? ans.options : [];
        if (aType === 'answer/match' || aType === 'answer/match/timeline' || aType === 'answer/match/rebus') {
            var left = [];
            var right = [];
            for (var m = 0; m < rawOpts.length; m++) {
                var o = rawOpts[m];
                if (!o) continue;
                var rich = extractOptionRich(o, num, targetTags);
                if (o.type === 'option_type/match/source' || o.type === 'option_type/match/timeline/date') {
                    left.push(rich);
                } else {
                    right.push(rich);
                }
            }
            item.matching = {
                leftLabel: ans.source_label || (aType === 'answer/match/timeline' ? 'Даты' : 'Левая часть'),
                rightLabel: ans.target_label || (aType === 'answer/match/timeline' ? 'События' : 'Правая часть'),
                left: left,
                right: right
            };
        } else if (aType === 'answer/groups') {
            var cats = [];
            var gItems = [];
            for (var g = 0; g < rawOpts.length; g++) {
                var go = rawOpts[g];
                if (!go) continue;
                var gRich = extractOptionRich(go, num, targetTags);
                if (go.type === 'option_type/group') cats.push(gRich);
                else gItems.push(gRich);
            }
            item.groupsData = { categories: cats, items: gItems };
        } else if (aType === 'answer/order/multiple' && Array.isArray(ans.group_options)) {
            item.orderGroups = ans.group_options.map(function(grp, gi) {
                var gTitle = stripHtml(grp.title || grp.text || grp.name || ('Группа ' + (gi + 1)));
                var gOpts = Array.isArray(grp.options)
                    ? grp.options.map(function(o) { return extractOptionRich(o, num, targetTags); })
                    : [];
                return { title: gTitle, options: gOpts };
            });
        } else if (aType === 'answer/table') {
            var tableOpt = rawOpts.find(function(o) { return o && o.table; }) || rawOpts[0];
            if (tableOpt && tableOpt.table) {
                item.tableData = formatTableObject(tableOpt.table, ans.cell_types, num, targetTags);
            }
        } else if (aType === 'answer/grid' && Array.isArray(ans.cells)) {
            var gridRowsMap = {};
            var gridCellOpts = [];
            for (var cIdx = 0; cIdx < ans.cells.length; cIdx++) {
                var cell = ans.cells[cIdx];
                if (!cell) continue;
                var r = cell.row !== undefined ? cell.row : 0;
                var c = cell.column !== undefined ? cell.column : 0;
                if (!gridRowsMap[r]) gridRowsMap[r] = {};
                var cTxt = stripHtml(cell.text || cell.value || '');
                if (Array.isArray(cell.options) && cell.options.length > 0) {
                    gridCellOpts.push({
                        cell: '[' + (r + 1) + ':' + (c + 1) + ']',
                        options: cell.options.map(function(o) { return extractOptionRich(o, num, targetTags); })
                    });
                    if (!cTxt) cTxt = '[Выбор ' + (r + 1) + ':' + (c + 1) + ']';
                } else if (!cTxt && cell.input_type === 'manual_input') {
                    cTxt = '[Ввод ' + (r + 1) + ':' + (c + 1) + ']';
                }
                gridRowsMap[r][c] = cTxt;
            }
            var gRowKeys = Object.keys(gridRowsMap).map(Number).sort(function(a, b) { return a - b; });
            var gridRows = gRowKeys.map(function(rk) {
                var ck = Object.keys(gridRowsMap[rk]).map(Number).sort(function(a, b) { return a - b; });
                return ck.map(function(ci) { return gridRowsMap[rk][ci]; });
            });
            item.tableData = { rows: gridRows, cellOptions: gridCellOpts };
        } else {
            if (rawOpts.length > 0) {
                item.options = rawOpts.map(function(o) { return extractOptionRich(o, num, targetTags); });
            }
            if (Array.isArray(ans.text_position) && ans.text_position.length > 0) {
                var sortedGaps = ans.text_position.slice().sort(function(a, b) { return (a.position || 0) - (b.position || 0); });
                item.gaps = sortedGaps.map(function(tp, gi) {
                    var tpOpts = Array.isArray(tp.options)
                        ? tp.options.map(function(o) { return extractOptionRich(o, num, targetTags); })
                        : [];
                    return { positionIndex: gi + 1, options: tpOpts };
                });
            }
            if (Array.isArray(ans.image_gaps_positions) && ans.image_gaps_positions.length > 0) {
                item.imageGaps = ans.image_gaps_positions.map(function(zp, zi) {
                    var coords = zp.coordinates ? ('x=' + Math.round(zp.coordinates.x_coordinate || 0) + '%, y=' + Math.round(zp.coordinates.y_coordinate || 0) + '%') : '';
                    return { label: 'Зона ' + (zi + 1) + (coords ? ' (' + coords + ')' : '') };
                });
            }
        }

        if (targetTags.length > 0) {
            item.imageTags = targetTags;
        }
        return item;
    }

    function findReduxStore() {
        var root = document.getElementById('app') || document.getElementById('root') || document.body;
        if (!root) return null;
        var keys = Object.keys(root);
        var startFiber = null;
        for (var i = 0; i < keys.length; i++) {
            if (keys[i].indexOf('__reactContainer$') === 0 || keys[i].indexOf('__reactFiber$') === 0 || keys[i].indexOf('__reactInternalInstance$') === 0) {
                startFiber = root[keys[i]];
                break;
            }
        }
        if (!startFiber) return null;
        if (startFiber.current && !startFiber.child) startFiber = startFiber.current;
        var queue = [startFiber];
        var visited = 0;
        while (queue.length > 0 && visited < 6000) {
            var node = queue.shift();
            visited++;
            if (!node) continue;
            var mp = node.memoizedProps;
            if (mp) {
                if (mp.store && typeof mp.store.getState === 'function') return mp.store;
                if (mp.value && mp.value.store && typeof mp.value.store.getState === 'function') return mp.value.store;
            }
            var sn = node.stateNode;
            if (sn && sn.store && typeof sn.store.getState === 'function') return sn.store;
            if (node.child) queue.push(node.child);
            if (node.sibling) queue.push(node.sibling);
        }
        return null;
    }

    function findAttemptInState(state) {
        if (!state || typeof state !== 'object') return null;
        if (state.PLAYER && state.PLAYER.challengeCurrentAttempt) return state.PLAYER.challengeCurrentAttempt;
        if (state.challengeCurrentAttempt) return state.challengeCurrentAttempt;
        var keys = Object.keys(state);
        for (var i = 0; i < keys.length; i++) {
            var slice = state[keys[i]];
            if (slice && typeof slice === 'object' && slice.challengeCurrentAttempt) {
                return slice.challengeCurrentAttempt;
            }
        }
        return null;
    }

    function extractTasksFromCapturedObject(obj) {
        if (!obj || typeof obj !== 'object') return [];
        var out = [];
        var groups = obj.challenge_test_groups || obj.test_groups || obj.groups;
        if (Array.isArray(groups) && groups.length > 0) {
            var seq = 0;
            for (var gIdx = 0; gIdx < groups.length; gIdx++) {
                var g = groups[gIdx];
                if (!g) continue;
                var gTitle = g.title || g.name || '';
                if (!gTitle && g.test_group_num !== undefined && g.test_group_num !== null) {
                    gTitle = 'Блок ' + g.test_group_num;
                }
                gTitle = gTitle ? stripHtml(gTitle) : '';
                var gTasks = g.challenge_tasks || g.tasks || [];
                if (Array.isArray(gTasks)) {
                    for (var tIdx = 0; tIdx < gTasks.length; tIdx++) {
                        var t = gTasks[tIdx];
                        if (!t) continue;
                        out.push(buildStructuredTask(t, seq, gTitle));
                        seq++;
                    }
                }
            }
        } else {
            var flatTasks = obj.challenge_tasks || obj.tasks;
            if (Array.isArray(flatTasks) && flatTasks.length > 0) {
                for (var ti = 0; ti < flatTasks.length; ti++) {
                    if (flatTasks[ti]) out.push(buildStructuredTask(flatTasks[ti], ti, ''));
                }
            }
        }
        return out;
    }

    var tasks = [];
    var source = 'none';
    try {
        var captured = window.__meshCapturedChallengeJson;
        if (typeof captured === 'string') {
            captured = JSON.parse(captured);
        }
        if (captured) {
            tasks = extractTasksFromCapturedObject(captured);
            if (tasks.length > 0) source = 'api_intercept';
        }
    } catch (e) {}

    var store = tasks.length === 0 ? findReduxStore() : null;
    if (store) {
        try {
            var state = store.getState();
            var attempt = findAttemptInState(state);
            var groups = attempt && attempt.groups;
            if (Array.isArray(groups) && groups.length > 0) {
                var seq = 0;
                for (var gIdx = 0; gIdx < groups.length; gIdx++) {
                    var g = groups[gIdx];
                    var gTitle = g && (g.title || g.name || '') ? stripHtml(g.title || g.name) : '';
                    if (g && Array.isArray(g.tasks)) {
                        for (var tIdx = 0; tIdx < g.tasks.length; tIdx++) {
                            var t = g.tasks[tIdx];
                            if (!t) continue;
                            tasks.push(buildStructuredTask(t, seq, gTitle));
                            seq++;
                        }
                    }
                }
                if (tasks.length > 0) source = 'redux';
            } else if (attempt && Array.isArray(attempt.tasks) && attempt.tasks.length > 0) {
                for (var ti = 0; ti < attempt.tasks.length; ti++) {
                    if (attempt.tasks[ti]) tasks.push(buildStructuredTask(attempt.tasks[ti], ti, ''));
                }
                if (tasks.length > 0) source = 'redux';
            }
        } catch (e) {}
    }

    if (tasks.length === 0) {
        var selectors = [
            '[data-testid*="question"]',
            '[data-testid*="task"]',
            '[class*="question"]',
            '[class*="Question"]',
            '[class*="task-item"]',
            '[class*="TaskItem"]'
        ];
        var nodes = [];
        for (var si = 0; si < selectors.length; si++) {
            var found = document.querySelectorAll(selectors[si]);
            if (found && found.length > 0) {
                nodes = Array.from(found);
                break;
            }
        }
        if (nodes.length > 0) {
            source = 'dom';
            nodes.forEach(function(el, idx) {
                var clone = el.cloneNode(true);
                var katexAnns = clone.querySelectorAll('annotation[encoding="application/x-tex"]');
                for (var k = 0; k < katexAnns.length; k++) {
                    var kr = katexAnns[k].closest('.katex') || katexAnns[k].parentElement;
                    var tv = (katexAnns[k].textContent || '').trim();
                    if (kr && tv) kr.replaceWith(document.createTextNode(' ' + DOLLAR + tv + DOLLAR + ' '));
                }
                var imgs = el.querySelectorAll('img');
                var tags = [];
                for (var ii = 0; ii < imgs.length; ii++) {
                    var im = imgs[ii];
                    if (im.naturalWidth >= 32 || im.width >= 32) {
                        var tg = registerImage(im.currentSrc || im.src, idx + 1);
                        if (tg && tags.indexOf(tg) === -1) tags.push(tg);
                    }
                }
                var text = (clone.innerText || clone.textContent || '').replace(/\s+/g, ' ').trim();
                if (text.length > 0 || tags.length > 0) {
                    var domTask = { number: String(idx + 1), text: text };
                    if (tags.length > 0) domTask.imageTags = tags;
                    tasks.push(domTask);
                }
            });
        } else {
            var allDomImgs = document.querySelectorAll('img');
            for (var di = 0; di < allDomImgs.length; di++) {
                var dim = allDomImgs[di];
                if ((dim.naturalWidth >= 64 && dim.naturalHeight >= 64) && dim.src) {
                    registerImage(dim.currentSrc || dim.src, 1);
                }
            }
        }
    }

    function fetchImageAsDataUrl(url) {
        return fetch(url, { credentials: 'include' }).then(function(resp) {
            if (!resp.ok) throw new Error('HTTP ' + resp.status);
            return resp.blob();
        }).then(function(blob) {
            return new Promise(function(resolve) {
                var reader = new FileReader();
                reader.onloadend = function() { resolve(typeof reader.result === 'string' ? reader.result : ''); };
                reader.onerror = function() { resolve(''); };
                reader.readAsDataURL(blob);
            });
        }).catch(function() {
            return new Promise(function(resolve) {
                try {
                    var img = new Image();
                    img.crossOrigin = 'anonymous';
                    img.onload = function() {
                        try {
                            var canvas = document.createElement('canvas');
                            canvas.width = img.naturalWidth || img.width;
                            canvas.height = img.naturalHeight || img.height;
                            canvas.getContext('2d').drawImage(img, 0, 0);
                            resolve(canvas.toDataURL('image/png'));
                        } catch (err) { resolve(''); }
                    };
                    img.onerror = function() { resolve(''); };
                    img.src = url;
                } catch (e) { resolve(''); }
            });
        });
    }

    var limitedImages = imageRegistry.slice(0, 8);
    Promise.all(limitedImages.map(function(entry) {
        if (entry.url.indexOf('data:') === 0) {
            return Promise.resolve({ url: entry.url, dataUrl: entry.url, tag: entry.tag, tasks: entry.tasks });
        }
        return fetchImageAsDataUrl(entry.url).then(function(dataUrl) {
            return { url: entry.url, dataUrl: dataUrl || '', tag: entry.tag, tasks: entry.tasks };
        });
    })).then(function(resolvedImages) {
        var payload = JSON.stringify({
            title: document.title || '',
            url: window.location.href || '',
            source: source,
            tasks: tasks,
            images: resolvedImages,
            rawText: tasks.length === 0 ? ((document.body && document.body.innerText) ? document.body.innerText.trim() : '') : ''
        });
        if (window.MeshCdzBridge && typeof window.MeshCdzBridge.onTasksExtracted === 'function') {
            window.MeshCdzBridge.onTasksExtracted(NONCE, payload);
        }
    }).catch(function() {
        var payload = JSON.stringify({
            title: document.title || '',
            url: window.location.href || '',
            source: source,
            tasks: tasks,
            images: limitedImages.map(function(e) { return { url: e.url, dataUrl: '', tag: e.tag, tasks: e.tasks }; }),
            rawText: tasks.length === 0 ? ((document.body && document.body.innerText) ? document.body.innerText.trim() : '') : ''
        });
        if (window.MeshCdzBridge && typeof window.MeshCdzBridge.onTasksExtracted === 'function') {
            window.MeshCdzBridge.onTasksExtracted(NONCE, payload);
        }
    });
})();
