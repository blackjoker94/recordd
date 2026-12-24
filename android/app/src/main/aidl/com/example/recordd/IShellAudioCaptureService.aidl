package com.example.recordd;

import android.os.ParcelFileDescriptor;

interface IShellAudioCaptureService {
    void destroy() = 16777114;

    int getUid() = 1;
    boolean hasCaptureAudioOutputPermission() = 2;
    String startCapture(in ParcelFileDescriptor writeFd, int preferredSampleRate, int sourcePreference) = 3;
    void stopCapture() = 4;
    boolean isCapturing() = 5;
    String getActiveSourceDescription() = 6;
}
