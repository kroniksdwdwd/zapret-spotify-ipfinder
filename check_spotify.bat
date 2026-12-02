@echo off
chcp 65001 >nul
setlocal EnableExtensions EnableDelayedExpansion
title Spotify IP

rem ============================================================
rem  Простая версия. Один файл.
rem  - берёт IP из ips.txt (резерв, ничего не удаляет)
rem  - добавляет IP из интернет-списков
rem  - полностью проверяет все найденные IP
rem  - все рабочие IP пишет в ips.txt и results.txt
rem  - показывает пинг и даёт выбрать IP для hosts
rem
rem  Двойной щелчок = найти, показать меню и обновить hosts
rem  check_spotify.bat check = только проверить, ничего не менять
rem ============================================================

set "DIR=%~dp0"
set "IPS=%DIR%ips.txt"
set "HOSTS=%SystemRoot%\System32\drivers\etc\hosts"
set "WORK=%TEMP%\spotify_ip"
set "MODE=%~1"

where curl.exe >nul 2>&1 || (
    echo Не найден curl.exe. Нужна Windows 10 или 11.
    pause
    exit /b 1
)

if /i not "%MODE%"=="check" (
    net session >nul 2>&1
    if errorlevel 1 (
        echo Нужны права администратора. Запускаю заново...
        powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs" >nul 2>&1
        exit /b
    )
)

if exist "%WORK%" rd /s /q "%WORK%" >nul 2>&1
mkdir "%WORK%" >nul 2>&1
if not exist "%IPS%" type nul > "%IPS%"

echo ============================================
echo    Spotify IP - поиск и обновление hosts
echo ============================================
echo.

rem ---------- домены и ожидаемые ответы ----------
> "%WORK%\domains.txt" echo spotify.com;/;301,302,303,307,308
>>"%WORK%\domains.txt" echo www.spotify.com;/;301,302,303,307,308
>>"%WORK%\domains.txt" echo api.spotify.com;/v1/me;401
>>"%WORK%\domains.txt" echo login5.spotify.com;/;404
>>"%WORK%\domains.txt" echo encore.scdn.co;/;200,403
>>"%WORK%\domains.txt" echo gew1-spclient.spotify.com;/metadata/4/track/3n3Ppam7vgaVa1iaRUc9Lp;401
>>"%WORK%\domains.txt" echo spclient.wg.spotify.com;/metadata/4/track/3n3Ppam7vgaVa1iaRUc9Lp;401
>>"%WORK%\domains.txt" echo api-partner.spotify.com;/pathfinder/v1/query;401
>>"%WORK%\domains.txt" echo aet.spotify.com;/;404
>>"%WORK%\domains.txt" echo accounts.spotify.com;/login;200,307
>>"%WORK%\domains.txt" echo open.spotify.com;/;200
>>"%WORK%\domains.txt" echo accounts.scdn.co;/;200,403
>>"%WORK%\domains.txt" echo gew1-dealer.spotify.com;/;401
>>"%WORK%\domains.txt" echo www-growth.scdn.co;/;200,403
>>"%WORK%\domains.txt" echo scdn.co;/;200,403
>>"%WORK%\domains.txt" echo www.scdn.co;/;200,403
>>"%WORK%\domains.txt" echo i.scdn.co;/image/ab67616d00001e02ff9ca10b55ce82ae553c8228;200

rem ---------- резерв из ips.txt ----------
type nul > "%WORK%\raw.txt"
for /f "usebackq tokens=1 delims= " %%A in ("%IPS%") do >>"%WORK%\raw.txt" echo %%A

rem ---------- IP из интернет-списков ----------
echo Загрузка списков...
> "%WORK%\online.txt" (
    for %%U in (
        "https://raw.githubusercontent.com/ImMALWARE/dns.malw.link/master/hosts"
        "https://raw.githubusercontent.com/Internet-Helper/GeoHideDNS/main/hosts/hosts"
        "https://raw.githubusercontent.com/Internet-Helper/GeoHideDNS/main/hosts/eu/hosts"
        "https://raw.githubusercontent.com/Internet-Helper/GeoHideDNS/main/hosts/us/hosts"
        "https://raw.githubusercontent.com/StressOzz/Zapret-Manager/main/files/GeoHide_hosts_EU"
        "https://raw.githubusercontent.com/StressOzz/Zapret-Manager/main/files/GeoHide_hosts_RU"
        "https://raw.githubusercontent.com/StressOzz/Zapret-Manager/main/files/GeoHide_hosts_US"
    ) do (
        for /f "usebackq tokens=1 delims= " %%A in (`curl.exe -sS -L --max-time 10 "%%~U" 2^>nul ^| findstr /i /c:"spotify.com" /c:"scdn.co" /c:"spotifycdn"`) do (
            echo %%A
        )
    )
)
type "%WORK%\online.txt" >> "%WORK%\raw.txt"

rem ---------- убираем мусор и повторы ----------
type nul > "%WORK%\candidates.txt"
set /a COUNT=0
for /f "usebackq delims=" %%A in ("%WORK%\raw.txt") do (
    echo(%%A|findstr /r "^[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*$" >nul 2>&1
    if not errorlevel 1 (
        echo(%%A|findstr /r "^0\. ^10\. ^127\. ^169\.254\. ^192\.168\." >nul 2>&1
        if errorlevel 1 (
            findstr /x /c:"%%A" "%WORK%\candidates.txt" >nul 2>&1 || (
                >>"%WORK%\candidates.txt" echo %%A
                set /a COUNT+=1
            )
        )
    )
)

if !COUNT!==0 (
    echo.
    echo Не удалось получить IP.
    echo Проверьте интернет или добавьте IP в ips.txt
    goto :done
)
echo Найдено адресов: !COUNT!
echo.

rem ---------- шаг 1: open.spotify.com ----------
echo Проверяю open.spotify.com...
type nul > "%WORK%\alive.txt"
set /a ALIVE=0
for /f "usebackq delims=" %%I in ("%WORK%\candidates.txt") do (
    set "CODE=000"
    for /f "usebackq delims=" %%C in (`curl.exe -sS -o NUL --connect-timeout 4 --max-time 8 --resolve "open.spotify.com:443:%%I" -w "%%{http_code}" "https://open.spotify.com/" 2^>nul`) do set "CODE=%%C"
    if "!CODE!"=="200" (
        >>"%WORK%\alive.txt" echo %%I
        set /a ALIVE+=1
        echo   [+] %%I
    ) else (
        echo   [-] %%I  !CODE!
    )
)

if !ALIVE!==0 (
    echo.
    echo Ни один IP не открыл open.spotify.com.
    echo Проверьте интернет или добавьте рабочие IP в ips.txt
    goto :done
)
echo.

rem ---------- шаг 2: полная проверка всех живых IP ----------
echo Полная проверка всех найденных IP...
type nul > "%WORK%\all_results.txt"
type nul > "%WORK%\working_raw.txt"
for /f "usebackq delims=" %%I in ("%WORK%\alive.txt") do (
    echo.
    echo Проверяю %%I
    call :full_test "%%I"
)

rem ---------- сортировка рабочих: больше доменов, меньше пинг ----------
set "HAS_WORKING=0"
for %%A in ("%WORK%\working_raw.txt") do if not %%~zA==0 set "HAS_WORKING=1"

if "!HAS_WORKING!"=="1" (
    type nul > "%WORK%\working_key.txt"
    for /f "usebackq tokens=1-3 delims=;" %%a in ("%WORK%\working_raw.txt") do (
        set /a K=100-%%b
        if !K! LSS 100 set "K=0!K!"
        set "P=00000%%c"
        set "P=!P:~-5!"
        >>"%WORK%\working_key.txt" echo !K!;!P!;%%a;%%b;%%c
    )
    sort "%WORK%\working_key.txt" > "%WORK%\working.txt"
)

rem ---------- results.txt: все проверенные IP ----------
> "%DIR%results.txt" (
    echo Spotify IP - %DATE% %TIME%
    echo.
    echo Все проверенные IP:
    for /f "usebackq tokens=1-3 delims=;" %%a in ("%WORK%\all_results.txt") do (
        if %%b GEQ 9 (
            echo %%a - %%b/17 - пинг %%c мс - РАБОТАЕТ
        ) else (
            echo %%a - %%b/17 - пинг %%c мс - не подходит
        )
    )
    echo.
    if "!HAS_WORKING!"=="1" (
        echo Рабочие IP:
        for /f "usebackq tokens=3-5 delims=;" %%a in ("%WORK%\working.txt") do echo %%a - %%b/17 - пинг %%c мс
    ) else (
        echo Рабочие IP не найдены.
    )
)

if "!HAS_WORKING!"=="0" (
    echo.
    echo Подходящий IP не найден.
    echo Проверьте интернет или добавьте рабочие IP в ips.txt
    goto :done
)

rem ---------- меню выбора ----------
set /a N=0
set "W_FIRST="
> "%WORK%\menu.txt" (
    for /f "usebackq tokens=3-5 delims=;" %%a in ("%WORK%\working.txt") do (
        set /a N+=1
        if !N!==1 set "W_FIRST=%%a"
        echo !N!;%%a;%%b;%%c
    )
)

echo.
echo ============================================
echo  Рабочие IP:
for /f "usebackq tokens=1-4 delims=;" %%a in ("%WORK%\menu.txt") do echo   %%a. %%b - %%c/17 доменов - пинг %%d мс
echo ============================================
echo.

if /i "%MODE%"=="check" (
    echo Режим проверки: hosts не изменён.
    goto :done
)

rem ---------- все рабочие IP дописываем в ips.txt ----------
rem пересобираем файл, чтобы у каждой строки был перевод строки
type nul > "%WORK%\ips_new.txt"
for /f "usebackq delims=" %%L in ("%IPS%") do >>"%WORK%\ips_new.txt" echo %%L
type nul > "%WORK%\existing.txt"
for /f "usebackq tokens=1 delims= " %%A in ("%WORK%\ips_new.txt") do >>"%WORK%\existing.txt" echo %%A
for /f "usebackq tokens=1-3 delims=;" %%a in ("%WORK%\working_raw.txt") do (
    findstr /x /c:"%%a" "%WORK%\existing.txt" >nul 2>&1 || (
        >>"%WORK%\ips_new.txt" echo %%a
        >>"%WORK%\existing.txt" echo %%a
    )
)
attrib -r "%IPS%" >nul 2>&1
copy /y "%WORK%\ips_new.txt" "%IPS%" >nul
echo.
echo ips.txt: все рабочие IP добавлены.

set "CHOICE="
set /p "CHOICE=Выберите номер IP для hosts [1]: "
if "!CHOICE!"=="" set "CHOICE=1"
echo !CHOICE!|findstr /r "^[1-9][0-9]*$" >nul 2>&1 || set "CHOICE=1"
if !CHOICE! GTR !N! set "CHOICE=1"

set "SEL_IP="
for /f "usebackq tokens=1-4 delims=;" %%a in ("%WORK%\menu.txt") do (
    if "%%a"=="!CHOICE!" (
        set "SEL_IP=%%b"
        set "SEL_PASS=%%c"
        set "SEL_PING=%%d"
    )
)
if "!SEL_IP!"=="" set "SEL_IP=!W_FIRST!"

set "SAFE=!SEL_IP:.=_!"
set "PASSFILE=%WORK%\pass_!SAFE!.txt"

echo.
echo Выбран IP: !SEL_IP! - !SEL_PASS!/17 доменов - пинг !SEL_PING! мс

rem ---------- обновляем hosts ----------
copy /y "%HOSTS%" "%DIR%hosts.backup" >nul 2>&1
attrib -r "%HOSTS%" >nul 2>&1
findstr /i /v /c:"spotify.com" /c:"scdn.co" /c:"spotifycdn" "%HOSTS%" > "%WORK%\hosts.new" 2>nul
if not exist "%WORK%\hosts.new" type nul > "%WORK%\hosts.new"
for /f "usebackq delims=" %%D in ("!PASSFILE!") do >>"%WORK%\hosts.new" echo !SEL_IP! %%D

copy /y "%WORK%\hosts.new" "%HOSTS%" >nul
if errorlevel 1 (
    echo hosts: ошибка записи. Запустите от администратора.
) else (
    echo hosts: обновлён.
    ipconfig /flushdns >nul
    echo DNS кэш сброшен.
)
echo.
echo Готово. Перезапустите Spotify, если он открыт.
goto :done

rem ============================================================
rem  Полная проверка одного IP
rem ============================================================
:full_test
set "TEST_IP=%~1"
set "SAFE=!TEST_IP:.=_!"
type nul > "%WORK%\pass_!SAFE!.txt"
set /a PASS=0
for /f "usebackq delims=" %%L in ("%WORK%\domains.txt") do (
    for /f "tokens=1-3 delims=;" %%a in ("%%L") do (
        set "CODE=000"
        for /f "usebackq delims=" %%C in (`curl.exe -sS -o NUL --connect-timeout 4 --max-time 8 --resolve "%%a:443:!TEST_IP!" -w "%%{http_code}" "https://%%a%%b" 2^>nul`) do set "CODE=%%C"
        echo ,%%c,|findstr /c:",!CODE!," >nul 2>&1
        if not errorlevel 1 (
            >>"%WORK%\pass_!SAFE!.txt" echo %%a
            set /a PASS+=1
            echo   [+] %%a
        ) else (
            echo   [-] %%a  !CODE!
        )
    )
)
call :get_ping "!TEST_IP!"
>>"%WORK%\all_results.txt" echo !TEST_IP!;!PASS!;!PING!
if !PASS! GEQ 9 (
    >>"%WORK%\working_raw.txt" echo !TEST_IP!;!PASS!;!PING!
)
exit /b

rem ============================================================
rem  Пинг через TCP-подключение, в миллисекундах
rem ============================================================
:get_ping
set "PING=0"
set "TT="
for /f "usebackq delims=" %%C in (`curl.exe -sS -o NUL --connect-timeout 4 --max-time 8 --resolve "open.spotify.com:443:%~1" -w "%%{time_connect}" "https://open.spotify.com/" 2^>nul`) do set "TT=%%C"
if not "!TT!"=="" (
    for /f "tokens=1,2 delims=." %%x in ("!TT!") do (
        set "SEC=%%x"
        set "MS=%%y000"
        set "MS=!MS:~0,3!"
        set /a PING=SEC*1000 + 1!MS! - 1000
    )
)
exit /b

:done
rd /s /q "%WORK%" >nul 2>&1
echo.
pause
exit /b
