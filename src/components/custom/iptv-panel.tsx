'use client';

import { useCallback, useEffect, useState } from 'react';
import { api, type IptvStatusResponse } from '@/lib/client-api';
import { copyToClipboard } from '@/lib/clipboard';
import { useAuth } from '../auth';
import { useToast } from '../toast';
import { SectionTitle } from '../settings-shared';

export function IptvPanel() {
  const { verified, openLogin } = useAuth();
  const { toast } = useToast();

  const [status, setStatus] = useState<IptvStatusResponse | null>(null);
  const [statusLoading, setStatusLoading] = useState(false);

  const [cookie, setCookie] = useState('');
  const [showCookie, setShowCookie] = useState(false);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const [messageOk, setMessageOk] = useState(false);

  const loadStatus = useCallback(async () => {
    if (!verified) return;
    setStatusLoading(true);
    try {
      const data = await api.iptvStatus();
      setStatus(data);
    } catch {
      setStatus(null);
    } finally {
      setStatusLoading(false);
    }
  }, [verified]);

  useEffect(() => {
    void loadStatus();
  }, [loadStatus]);

  const copySubscription = async (path: string, label: string) => {
    const origin = typeof window !== 'undefined' ? window.location.origin : '';
    const fullUrl = `${origin}${path}`;
    const ok = await copyToClipboard(fullUrl);
    if (ok) toast(`已复制 ${label} 地址`, 'success');
    else toast('复制失败，请手动复制', 'error');
  };

  const importCookie = async () => {
    if (!verified) {
      openLogin();
      return;
    }
    const payload = cookie.trim();
    if (!payload || busy) return;

    setBusy(true);
    setMessage('正在交给内置 IPTV 校验登录态…');
    setMessageOk(false);
    try {
      const result = await api.importYangshipinCookie(payload);
      setMessage(result.message);
      setMessageOk(result.success && result.authenticated);
      toast(
        result.success && result.authenticated ? '央视频登录态已导入' : result.message,
        result.success && result.authenticated ? 'success' : 'error'
      );
      if (result.success && result.authenticated) {
        void loadStatus();
      }
    } catch (error) {
      const text = error instanceof Error ? error.message : '导入失败，请稍后重试。';
      setMessage(text.replaceAll(payload, '[已隐藏]'));
      setMessageOk(false);
    } finally {
      setCookie('');
      setShowCookie(false);
      setBusy(false);
    }
  };

  return (
    <div className="space-y-6">
      {/* 内置 IPTV 运行状态与订阅地址 */}
      <section className="rounded-xl border border-line bg-chip/60 p-3.5 space-y-3">
        <SectionTitle
          title="内置 akiralereal/iptv 引擎"
          hint="已与当前站点单容器融合，直播页可直接观看"
          extra={
            <button
              type="button"
              className="btn-ghost btn-sm"
              onClick={() => void loadStatus()}
              disabled={statusLoading || !verified}
            >
              {statusLoading ? '检测中…' : '刷新状态'}
            </button>
          }
        />

        <div className="flex items-center gap-2 text-xs">
          <span
            className={`inline-block w-2 h-2 rounded-full shrink-0 ${
              status?.online ? 'bg-success' : 'bg-warning'
            }`}
          />
          <span className="text-content font-medium">
            {!verified
              ? '请先完成访问验证以查看运行状态'
              : status?.message || (statusLoading ? '正在检测内置 IPTV 状态…' : '暂未获取到状态')}
          </span>
        </div>

        {status && (
          <div className="space-y-2 pt-1 border-t border-line/70">
            <div className="flex items-center justify-between gap-2 text-xs">
              <span className="text-muted truncate">
                M3U 订阅：<code className="text-content">{status.m3uPath}</code>
              </span>
              {!status.hasPass && (
                <button
                  type="button"
                  className="btn-ghost btn-sm shrink-0"
                  onClick={() => void copySubscription(status.m3uPath, 'M3U 订阅')}
                >
                  复制地址
                </button>
              )}
            </div>
            <div className="flex items-center justify-between gap-2 text-xs">
              <span className="text-muted truncate">
                EPG 节目单：<code className="text-content">{status.epgPath}</code>
              </span>
              {!status.hasPass && (
                <button
                  type="button"
                  className="btn-ghost btn-sm shrink-0"
                  onClick={() => void copySubscription(status.epgPath, 'EPG 节目单')}
                >
                  复制地址
                </button>
              )}
            </div>
            {status.hasPass && (
              <p className="text-[11px] text-faint leading-relaxed">
                当前已启用 <code className="text-content">IPTV_PASS</code> 保护：外部播放器及管理后台请将
                <code className="text-content"> &lt;IPTV_PASS&gt; </code>
                替换为部署环境变量中的密码（例如 <code className="text-content">/你的密码/admin</code>）。
              </p>
            )}
            {status.adminPath && !status.hasPass && (
              <a
                className="inline-block text-xs text-accent hover:underline pt-0.5"
                href={status.adminPath}
                target="_blank"
                rel="noreferrer"
              >
                打开内置 IPTV 管理后台 →
              </a>
            )}
          </div>
        )}
      </section>

      {/* 央视频 Cookie 导入 */}
      <section>
        <SectionTitle title="央视频登录态" hint="用于内置 IPTV 的会员频道；公开频道无需登录" />
        <div className="space-y-3">
          <p className="text-xs leading-5 text-faint">
            在央视频官网登录后，从开发者工具 Network 中任一 yangshipin.cn 请求的 Request Headers 复制完整 Cookie，再粘贴到这里。Cookie 只通过本机 LibreTV 后端转交给内置 IPTV，不写入 LibreTV 配置或浏览器存储。
          </p>

          <label className="block text-xs font-medium text-content" htmlFor="yangshipin-cookie">
            央视频 Cookie
          </label>
          <div className="flex gap-2">
            <input
              id="yangshipin-cookie"
              type={showCookie ? 'text' : 'password'}
              className="input min-w-0 flex-1"
              value={cookie}
              onChange={(event) => setCookie(event.target.value)}
              autoComplete="off"
              autoCapitalize="off"
              spellCheck={false}
              maxLength={64 * 1024}
              placeholder="粘贴完整 Cookie 请求头值"
              aria-label="央视频 Cookie"
              disabled={busy}
            />
            <button
              type="button"
              className="btn-ghost btn-sm shrink-0"
              onClick={() => setShowCookie((value) => !value)}
              disabled={busy || !cookie}
              aria-pressed={showCookie}
            >
              {showCookie ? '隐藏' : '显示'}
            </button>
          </div>

          <button
            type="button"
            className="btn-primary btn-sm"
            onClick={importCookie}
            disabled={busy || !cookie.trim()}
          >
            {busy ? '校验中…' : '导入登录态'}
          </button>

          {message && (
            <p className={`text-xs leading-5 ${messageOk ? 'text-success' : 'text-faint'}`} role="status">
              {message}
            </p>
          )}

          <p className="text-[11px] leading-5 text-faint">
            Cookie 等同登录凭据，请勿发给他人或粘贴到聊天中。导入后内置 IPTV 会保存并自动续期；接管登录态可能使你电脑上的央视频网页退出登录。
          </p>
        </div>
      </section>
    </div>
  );
}
