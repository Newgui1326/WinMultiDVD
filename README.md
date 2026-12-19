WinMultiDVD

용량이 큰 Windows 10 및 Windows 11 설치 ISO 파일을 표준 4.7GB 공DVD 규격에 맞게 여러 장으로 분할하여 부팅 가능한 ISO로 만들어 주는 GUI 유틸리티입니다.
7-Zip이나 oscdimg 같은 외부 프로그램을 별도로 설치할 필요 없이, Windows에 기본 내장된 DISM과 IMAPI2 기능만을 사용하여 동작합니다. 본 프로젝트는 AI의 도움을 받아 만들어졌습니다.

주요 기능

• 표준 DVD 규격 자동 분할: 원본 ISO의 크기를 계산하여 4.7GB 공DVD 2장 또는 그 이상의 디스크로 자동 분할합니다.
• BIOS 및 UEFI 동시 부팅 지원: 구형 Legacy BIOS(MBR) 환경과 최신 UEFI(GPT) 환경 모두에서 부팅할 수 있도록 부트 섹터를 구성합니다.
• 디스크 교체 자동 감지: 설치 과정 중 DVD 1번 복사가 끝나면 교체 안내 화면이 표시되며, DVD 2번을 넣으면 별도의 키 입력 없이 자동으로 인식하여 복사를 진행합니다.
• 설치 후 임시 폴더 자동 정리: Windows 설치가 완료되고 첫 바탕화면에 진입하면 복사해 두었던 C:\Win_Temp 임시 폴더를 자동으로 삭제합니다.

사용 방법

1. Start.bat 파일을 실행합니다. 관리자 권한이 자동으로 요청됩니다.
2. 찾아보기 버튼을 눌러 원본 Windows 10 또는 Windows 11 .iso 파일을 선택합니다.
3. 시작 버튼을 누르고 ISO 생성이 완료될 때까지 기다립니다.
4. 생성된 MultiDVD_Output 폴더 안의 DVD1.iso, DVD2.iso 파일을 ImgBurn이나 Windows 기본 디스크 이미지 버너를 이용해 표준 4.7GB 공DVD에 기록합니다.

설치 시 주의사항

1. 대상 PC를 DVD 1번으로 부팅하면 설치 파일이 자동으로 C:\Win_Temp 경로로 복사됩니다.
2. 화면 안내에 따라 DVD 2번으로 교체하면 나머지 파일 복사가 마무리되고 Windows 설치 마법사가 실행됩니다.
3. 파티션 선택 화면에서 C: 드라이브를 포맷하거나 삭제하지 말고 그대로 선택한 상태에서 다음 버튼을 눌러야 합니다. 파티션을 포맷할 경우 미리 복사해 둔 설치 파일이 함께 삭제되어 설치가 중단됩니다.

고지사항 및 라이선스

• Windows는 미국 및 기타 국가에서 등록된 Microsoft Corporation의 등록상표이며, 본 프로젝트는 Microsoft와 무관한 개인 오픈소스 도구입니다.
• 본 소프트웨어는 MIT License에 따라 배포됩니다.

WinMultiDVD (English)

A GUI utility that splits oversized Windows 10 and Windows 11 installation ISO images into multiple bootable standard 4.7GB DVD ISOs.
It relies solely on built-in Windows features (DISM and IMAPI2) without requiring third-party tools such as 7-Zip or oscdimg. This project was created with the assistance of AI.

Key Features

• Automatic DVD Splitting: Calculates the source ISO size and splits it into two or more standard 4.7GB DVDs.
• Dual BIOS & UEFI Boot: Configures boot sectors to support both legacy BIOS (MBR) and modern UEFI (GPT) systems.
• Automatic Disc-Swap Detection: Prompts for disc replacement after DVD 1 finishes copying and automatically detects DVD 2 upon insertion without requiring keyboard input.
• Post-Install Automatic Cleanup: Automatically removes the temporary C:\Win_Temp folder upon reaching the desktop after Windows installation completes.

How to Use

1. Run Start.bat. Administrator privileges will be requested automatically.
2. Click 찾아보기 (Browse) and select your original Windows 10 or Windows 11 .iso file.
3. Click 시작 (Start) and wait until the ISO generation process finishes.
4. Burn the generated DVD1.iso and DVD2.iso files inside the MultiDVD_Output folder onto standard 4.7GB DVDs using ImgBurn or the built-in Windows Disc Image Burner.

Installation Notes

1. Boot the target PC from DVD 1. The installer will automatically copy setup files to C:\Win_Temp.
2. When prompted on screen, swap to DVD 2 to complete the file copy and launch the Windows Setup wizard.
3. On the partition selection screen, do not format or delete the C: drive—select it as-is and click Next. Formatting the partition will erase the copied setup files and interrupt the installation.

Disclaimer & License

• Windows is a registered trademark of Microsoft Corporation in the United States and other countries. This project is an independent open-source utility and is not affiliated with Microsoft Corporation.
• Distributed under the MIT License.
