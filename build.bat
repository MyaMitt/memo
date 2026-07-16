@echo off
chcp 65001 > nul
SETLOCAL EnableDelayedExpansion

:: --- 설정 부분 ---
:: 압축 파일이 저장될 경로를 지정하세요 (현재 폴더는 .)
SET "OUTPUT_DIR=."
:: ----------------

echo [1/5] 날짜 및 시간 정보 추출 중...

:: PowerShell을 사용하여 포맷 고정 추출
for /f "tokens=*" %%i in ('powershell -NoProfile -Command "Get-Date -Format 'yyyyMMdd_HHmmss'"') do set "TIMESTAMP=%%i"

set "ZIP_NAME=office_!TIMESTAMP!.zip"

echo 현재 빌드 태그: !TIMESTAMP!

echo [2/5] 기존 빌드 캐시 삭제 중...
if exist "build\web" (
    rd /s /q "build\web"
)

echo [3/5] Flutter Web 빌드 시작...
:: --build-name에 타임스탬프를 넣어 캐시 문제를 방지합니다.
call fvm flutter build web --release --base-href "/memo/" --pwa-strategy=none --build-name="1.0.!TIMESTAMP!" --build-number=!TIMESTAMP:~0,8!

if %ERRORLEVEL% NEQ 0 (
    echo [ERROR] 빌드에 실패했습니다.
    pause
    exit /b %ERRORLEVEL%
)

echo [4/5] 빌드 결과물 ZIP 압축 중...
:: PowerShell의 Compress-Archive 기능을 사용하여 build\web 폴더 내부 파일만 압축
powershell -NoProfile -Command "Compress-Archive -Path 'build\web\*' -DestinationPath '%OUTPUT_DIR%\%ZIP_NAME%' -Force"

if %ERRORLEVEL% NEQ 0 (
    echo [ERROR] 압축에 실패했습니다.
    pause
    exit /b %ERRORLEVEL%
)

echo [5/5] 작업 완료 및 정리...
:: (선택 사항) 빌드 폴더를 그대로 둘지 결정. 일단은 유지합니다.

echo.
echo ======================================================
echo 배포용 압축 파일이 생성되었습니다!
echo 파일명: %ZIP_NAME%
echo 경로: %CD%
echo ======================================================
pause