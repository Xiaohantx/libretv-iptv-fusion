import { NextResponse } from 'next/server';
import { guardRequest, jsonError } from '@/lib/api-guard';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

function getIptvPassPrefix(): string {
  const raw = (process.env.IPTV_PASS || process.env.mpass || '').trim().replace(/^\/+|\/+$/g, '');
  return raw ? `/${raw}` : '';
}

/**
 * 查询内置 akiralereal/iptv 服务运行状态与可用频道数量。
 * 仅在鉴权通过后可访问；不回传敏感密码原文（仅告知是否开启密码前缀及路径提示）。
 */
export async function GET(req: Request) {
  const guarded = guardRequest(req);
  if (guarded) return guarded;

  const internalUrl = (process.env.IPTV_INTERNAL_URL || 'http://127.0.0.1:1905').trim();
  const passPrefix = getIptvPassPrefix();
  const hasPass = Boolean(passPrefix);
  const publicAdminAllowed = process.env.ALLOW_PUBLIC_IPTV_ADMIN === '1';

  let playlistUrl: URL;
  try {
    const base = new URL(internalUrl);
    if (base.protocol !== 'http:') {
      return jsonError('iPTV 内部地址配置无效', 503);
    }
    playlistUrl = new URL(`${passPrefix}/interface.m3u`, base);
  } catch {
    return jsonError('iPTV 内部地址配置无效', 503);
  }

  try {
    const res = await fetch(playlistUrl, {
      cache: 'no-store',
      signal: AbortSignal.timeout(5_000),
    });
    if (!res.ok) {
      return NextResponse.json(
        {
          online: false,
          channelCount: 0,
          hasPass,
          m3uPath: hasPass ? '/<IPTV_PASS>/interface.m3u' : '/interface.m3u',
          epgPath: hasPass ? '/<IPTV_PASS>/playback.xml' : '/playback.xml',
          adminPath: hasPass ? '/<IPTV_PASS>/admin' : publicAdminAllowed ? '/admin' : null,
          message: `IPTV 正在初始化或返回 HTTP ${res.status}`,
        },
        { headers: { 'Cache-Control': 'no-store' } }
      );
    }

    const text = await res.text();
    const channelCount = (text.match(/^#EXTINF:/gm) || []).length;

    return NextResponse.json(
      {
        online: true,
        channelCount,
        hasPass,
        m3uPath: hasPass ? '/<IPTV_PASS>/interface.m3u' : '/interface.m3u',
        epgPath: hasPass ? '/<IPTV_PASS>/playback.xml' : '/playback.xml',
        adminPath: hasPass ? '/<IPTV_PASS>/admin' : publicAdminAllowed ? '/admin' : null,
        message: channelCount > 0 ? `内置 IPTV 运行中 · 已就绪 ${channelCount} 个频道` : '内置 IPTV 已启动，频道清单生成中…',
      },
      { headers: { 'Cache-Control': 'no-store' } }
    );
  } catch {
    return NextResponse.json(
      {
        online: false,
        channelCount: 0,
        hasPass,
        m3uPath: hasPass ? '/<IPTV_PASS>/interface.m3u' : '/interface.m3u',
        epgPath: hasPass ? '/<IPTV_PASS>/playback.xml' : '/playback.xml',
        adminPath: hasPass ? '/<IPTV_PASS>/admin' : publicAdminAllowed ? '/admin' : null,
        message: '内置 IPTV 服务暂未就绪，请稍后刷新',
      },
      { headers: { 'Cache-Control': 'no-store' } }
    );
  }
}
