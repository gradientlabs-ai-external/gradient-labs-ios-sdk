import UIKit
import WebKit

// MARK: - UIScrollViewDelegate

extension ChatViewController: UIScrollViewDelegate {
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if scrollView.contentOffset != .zero {
            scrollView.contentOffset = .zero
        }
    }
}

// MARK: - WKUIDelegate

extension ChatViewController: WKUIDelegate {
    /// target=_blank links don't reach decidePolicyFor as a same-WebView
    /// navigation; open them externally instead of spawning a child WebView.
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url {
            let external = ChatNavigationPolicy.strippingFragment(url)
            UIApplication.shared.open(external, options: [:], completionHandler: nil)
        }
        return nil
    }
}
