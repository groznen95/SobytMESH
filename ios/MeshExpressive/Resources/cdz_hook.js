(function() {
    if (window.__meshFetchHooked) return;
    window.__meshFetchHooked = true;

    function hasChallengeTasks(obj) {
        if (!obj || typeof obj !== 'object') return false;
        if (Array.isArray(obj.challenge_test_groups) && obj.challenge_test_groups.length > 0) return true;
        if (Array.isArray(obj.test_groups) && obj.test_groups.length > 0) return true;
        if (Array.isArray(obj.groups) && obj.groups.length > 0) return true;
        if (Array.isArray(obj.challenge_tasks) && obj.challenge_tasks.length > 0) return true;
        if (Array.isArray(obj.tasks) && obj.tasks.length > 0) return true;
        return false;
    }

    function tryCaptureChallengePayload(url, rawText) {
        try {
            if (!rawText || typeof rawText !== 'string') return;
            var trimmed = rawText.trim();
            if (trimmed.charAt(0) !== '{' && trimmed.charAt(0) !== '[') return;
            var u = String(url || '');
            var isChallengeApi = u.indexOf('/webtests/exam/rest/secure/challenge/') !== -1 ||
                u.indexOf('/exam/rest/secure/challenge/') !== -1 ||
                u.indexOf('/challenge/') !== -1;
            if (!isChallengeApi && trimmed.indexOf('challenge_test_groups') === -1) return;
            var parsed = JSON.parse(trimmed);
            if (hasChallengeTasks(parsed)) {
                window.__meshCapturedChallengeJson = parsed;
                window.__meshCapturedChallengeUrl = u;
                // iOS: тест часто живёт во вложенном фрейме — отдаём весь тест в приложение напрямую.
                try { window.webkit.messageHandlers.cdzCapture.postMessage({ url: u, json: JSON.stringify(parsed) }); } catch (e) {}
            }
        } catch (e) {}
    }

    if (typeof window.fetch === 'function') {
        var origFetch = window.fetch;
        window.fetch = function(input, init) {
            var reqUrl = typeof input === 'string' ? input : (input && input.url ? input.url : '');
            return origFetch.apply(this, arguments).then(function(response) {
                try {
                    var respUrl = (response && response.url) ? response.url : reqUrl;
                    if (respUrl && respUrl.indexOf('/challenge/') !== -1 && response && response.clone) {
                        response.clone().text().then(function(txt) {
                            tryCaptureChallengePayload(respUrl, txt);
                        }).catch(function() {});
                    }
                } catch (e) {}
                return response;
            });
        };
    }

    if (window.XMLHttpRequest && XMLHttpRequest.prototype) {
        var origOpen = XMLHttpRequest.prototype.open;
        var origSend = XMLHttpRequest.prototype.send;
        XMLHttpRequest.prototype.open = function(method, url) {
            this.__meshReqUrl = url ? String(url) : '';
            return origOpen.apply(this, arguments);
        };
        XMLHttpRequest.prototype.send = function() {
            var xhr = this;
            if (!xhr.__meshLoadHooked) {
                xhr.__meshLoadHooked = true;
                xhr.addEventListener('load', function() {
                    try {
                        var respUrl = xhr.responseURL || xhr.__meshReqUrl || '';
                        if (respUrl && respUrl.indexOf('/challenge/') !== -1) {
                            if (xhr.responseType === '' || xhr.responseType === 'text') {
                                tryCaptureChallengePayload(respUrl, xhr.responseText);
                            } else if (xhr.responseType === 'json' && xhr.response) {
                                tryCaptureChallengePayload(respUrl, JSON.stringify(xhr.response));
                            }
                        }
                    } catch (e) {}
                });
            }
            return origSend.apply(this, arguments);
        };
    }
})();
