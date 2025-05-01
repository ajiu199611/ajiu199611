const $ = new Env('ZNDS 自动签到');
const axios = require('axios');

// 配置环境变量
const username = process.env.ZNDS_USERNAME || '你的用户名';
const password = process.env.ZNDS_PASSWORD || '你的密码';
const cookie = process.env.ZNDS_COOKIE || '';
const notify = $.isNode() ? require('./sendNotify') : '';

let message = '';
let allCookies = '';

async function main() {
    const startTime = new Date().toISOString().slice(0, 19).replace('T', ' ');
    logHeader('ZNDS 签到任务开始', startTime);
    try {
        let authCookie = cookie;
        if (!authCookie) {
            logInfo('尝试登录');
            logInfo('正在登录...');
            authCookie = await login();
            if (!authCookie) {
                message += '登录失败，无法获取 cookie！\n';
                logError(message);
                await sendNotify(startTime);
                return;
            }
        }
        logInfo('开始签到...');
        await checkIn(authCookie);
    } catch (e) {
        message += `运行错误：${e.message}\n`;
        logError(`运行错误：${e.message}`);
    }
    logHeader('任务结束', startTime);
    await sendNotify(startTime);
}

async function login() {
    const loginUrl = 'https://www.znds.com/member.php?mod=logging&action=login&loginsubmit=yes&loginhash=Lq41A&inajax=1';
    const formData = `formhash=f949c4d3&referer=https%3A%2F%2Fwww.znds.com%2F.%2F&loginfield=username&username=${encodeURIComponent(username)}&password=${encodeURIComponent(password)}&questionid=0&answer=&cookietime=2592000`;

    try {
        const response = await axios.post(loginUrl, formData, {
            headers: {
                'Content-Type': 'application/x-www-form-urlencoded',
                'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/135.0.0.0 Safari/537.36',
                'Referer': 'https://www.znds.com/member.php?mod=logging&action=login&referer=',
                'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,image/apng,*/*;q=0.8',
                'Accept-Encoding': 'gzip, deflate, br, zstd',
                'Accept-Language': 'zh-CN,zh;q=0.9'
            }
        });

        let cookies = response.headers['set-cookie'] || [];
        allCookies = cookies.map(cookie => cookie.split(';')[0]).join('; ');
        let authCookie = cookies.find(cookie => cookie.includes('s9it_2132_auth'))?.split(';')[0] || '';
        if (!authCookie) {
            const regex = /s9it_2132_auth=([a-zA-Z0-9%]+)/;
            const match = response.data.match(regex);
            authCookie = match ? match[1] : '';
        }

        if (authCookie) {
            message += '登录成功！\n';
            logSuccess('登录成功');
            return authCookie;
        } else {
            message += '登录失败，未获取到 auth cookie！\n';
            logError('登录失败，未获取到 auth cookie');
        }
    } catch (e) {
        message += `登录错误：${e.message}\n`;
        logError(`登录错误：${e.message}`);
    }
    return '';
}

async function getFormHash() {
    try {
        logInfo('正在获取 ..');
        const response = await axios.get('https://www.znds.com/', {
            headers: {
                'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/135.0.0.0 Safari/537.36',
                'Cookie': allCookies || 's9it_2132_saltkey=aGG8wqQf',
                'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,image/apng,*/*;q=0.8',
                'Accept-Encoding': 'gzip, deflate, br, zstd',
                'Accept-Language': 'zh-CN,zh;q=0.9'
            }
        });
        const regex = /formhash=([a-zA-Z0-9]+)/;
        const match = response.data.match(regex);
        const formhash = match ? match[1] : '7e39d71f';
        logSuccess(`获取到 ${formhash}`);
        return formhash;
    } catch (e) {
        logError(`获取 formhash 失败：${e.message}`);
        return '7e39d71f';
    }
}

async function checkIn(authCookie) {
    const formhash = await getFormHash();
    const checkInUrl = `https://www.znds.com/plugin.php?id=ljdaka:daka&action=msg&formhash=${formhash}&infloat=yes&handlekey=ljdaka&inajax=1&ajaxtarget=fwin_content_ljdaka`;
    try {
        logInfo('正在签到');
        const response = await axios.get(checkInUrl, {
            headers: {
                'Cookie': allCookies || `s9it_2132_auth=${authCookie}; s9it_2132_saltkey=aGG8wqQf; s9it_2132_connect_is_bind=1; s9it_2132_nofavfid=1`,
                'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/135.0.0.0 Safari/537.36',
                'Referer': 'https://www.znds.com/',
                'Accept': '*/*',
                'Accept-Encoding': 'gzip, deflate, br, zstd',
                'Accept-Language': 'zh-CN,zh;q=0.9',
                'X-Requested-With': 'XMLHttpRequest'
            }
        });

        logInfo(`签到响应状态：${response.status}`);
        const responseData = response.data || '';
        const responsePreview = responseData.match(/<p>.*?<\/p>/)?.[0]?.replace(/<p>|<\/p>/g, '') || responseData.slice(0, 100);
        logInfo(`签到响应数据：${responsePreview}`);

        if (responseData.includes('您已累计打卡')) {
            const regex = /您已累计打卡(\d+)天获得(\d+)金币/;
            const match = responseData.match(regex);
            if (match) {
                message += `签到成功！累计打卡 ${match[1]} 天，获得 ${match[2]} 金币！\n`;
                logSuccess(`签到成功，累计 ${match[1]} 天，${match[2]} 金币`);
            } else {
                message += '签到成功，但未解析到具体金币信息！\n';
                logSuccess('签到成功，无具体金币信息');
            }
        } else if (responseData.includes('您今天已经打过卡了') || responseData.includes('您已打卡,请明日再来！')) {
            message += '今日已签到，无需重复签到！\n';
            logSuccess('今日已签到，无需重复签到');
        } else {
            message += '签到失败，未知响应内容！\n';
            logError(`签到失败，响应：${responsePreview}`);
        }
    } catch (e) {
        message += `签到错误：${e.message}\n`;
        logError(`签到错误：${e.message}`);
    }
}

async function sendNotify(startTime) {
    if (message && $.isNode()) {
        const notifyMessage = `==============================\nZNDS 自动签到 [${startTime}]\n==============================\n${message.replace(/！\n/g, '\n').split('\n').map(line => line ? `${line.includes('登录') ? '登录' : '签到'}：${line.replace(/，.*$/, '')}` : '').filter(line => line).join('\n')}`;
        logInfo('发送通知：');
        logInfo(notifyMessage);
        await notify.sendNotify($.name, notifyMessage);
    } else {
        logInfo(`无通知模块，消息：${message}`);
    }
}

// 美化日志函数
function logHeader(message, timestamp) {
    console.log(`\n==============================\n★★★ ${message} ★★★\n==============================\n`);
}

function logInfo(message) {
    console.log(`ℹ️ [信息] ${message}`);
}

function logSuccess(message) {
    console.log(`✅ [成功] ${message}`);
}

function logError(message) {
    console.log(`❌ [失败] ${message}`);
}

function Env(name) {
    const isNode = typeof module !== 'undefined' && !!module.exports;
    return {
        name: name,
        isNode: () => isNode
    };
}

main();