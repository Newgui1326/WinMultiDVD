# WinMultiDVD 1.5.1

Windows 설치 ISO가 DVD 한 장에 안 들어가서 만든 도구입니다.
ISO를 고르면 여러 장으로 나눠 주고, 설치할 때는 안내대로 DVD만 갈아 끼우면 됩니다.
Windows에 기본으로 있는 DISM과 IMAPI2만 씁니다. 만들 때 AI의 도움을 받았습니다.

## 만들기
1. ZIP을 풀고 `Start.bat`을 실행합니다. 관리자 권한이 필요합니다.
2. **찾아보기**로 ISO를 고르고 **시작**을 누릅니다.
3. 같은 폴더에 생긴 `원본이름_DVD1.iso`, `_DVD2.iso` …를 구우면 끝입니다.

## 설치하기
DVD 1번으로 부팅한 뒤, 디스크를 새로 밀지(Y) 기존 NTFS 볼륨을 쓸지(N) 고릅니다.
파일 복사가 끝날 때마다 다음 DVD를 넣어 주세요. 설치가 끝나고 처음 로그온하면 임시 폴더 `Win_Temp`는 알아서 지워집니다.

## 꼭 읽어 주세요
- **Y를 고르면 그 디스크는 전부 지워집니다.**
- 설치 화면에서 임시 파일이 있는 파티션은 포맷하거나 삭제하면 안 됩니다.
- **기존 DVD 청소**는 폴더 안의 ISO를 원본까지 모두 지웁니다.
- `Win_Temp`라는 이름의 폴더는 어느 드라이브에 있든 지워지니 미리 옮겨 두세요.
- Windows 11은 공식적으로 UEFI가 필요합니다.

## 라이선스
MIT License. Microsoft와는 관계없는 개인 프로젝트이며, Windows 이미지와 라이선스는 들어 있지 않습니다.

# WinMultiDVD 1.5.1

I made this because Windows install ISOs no longer fit on a single DVD.
Pick an ISO, and it splits it across several discs. During setup, just swap discs when asked.
It uses only DISM and IMAPI2, which come with Windows. Built with help from AI.

## Creating the discs
1. Unzip and run `Start.bat` (administrator rights required).
2. Click **찾아보기** (Browse), choose your ISO, then click **시작** (Start).
3. Burn `<name>_DVD1.iso`, `_DVD2.iso`, and so on from the same folder.

## Installing
Boot from disc 1 and choose whether to wipe a disk (Y) or use an existing NTFS volume (N).
Insert each disc when prompted. The temporary `Win_Temp` folder is removed at your first logon.

## Please read
- **Choosing Y erases the entire selected disk.**
- Do not format or delete the partition holding the temporary files.
- **기존 DVD 청소** (Clean old DVDs) deletes every ISO in the folder, including the source.
- Any folder named `Win_Temp` on any drive will be deleted, so move yours first.
- Windows 11 officially requires UEFI.
- The program's interface is in Korean.

## License
MIT License. A personal project, not affiliated with Microsoft. No Windows images or licenses are included.
