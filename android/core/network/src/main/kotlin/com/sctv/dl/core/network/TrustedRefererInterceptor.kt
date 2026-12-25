package com.sctv.dl.core.network

import com.sctv.dl.core.model.MEDIA_REFERER
import com.sctv.dl.core.model.isTrustedMediaUrl
import okhttp3.Interceptor
import okhttp3.Response

/**
 * OkHttp interceptor that attaches the official SCTV web `Referer` header strictly for
 * allowlisted upstream media origins.
 *
 * Security invariant: `Referer: https://kscgc.scgchc.com/` is injected if and only if
 * [isTrustedMediaUrl] accepts the request URL so the header is never leaked to untrusted hosts
 * or non-default ports.
 */
class TrustedRefererInterceptor : Interceptor {

    override fun intercept(chain: Interceptor.Chain): Response {
        val request = chain.request()

        if (!isTrustedMediaUrl(request.url.toString())) {
            return chain.proceed(request)
        }

        // Replace any existing Referer value rather than duplicating the header.
        val updatedRequest = request.newBuilder()
            .header(HEADER_REFERER, MEDIA_REFERER)
            .build()

        return chain.proceed(updatedRequest)
    }

    private companion object {
        const val HEADER_REFERER = "Referer"
    }
}
