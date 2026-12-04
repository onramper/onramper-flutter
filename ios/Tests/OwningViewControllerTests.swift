import XCTest
@testable import onramper_flutter

final class OwningViewControllerTests: XCTestCase {
    func test_findsTheViewControllerThatOwnsTheView() {
        let owner = UIViewController()
        let wrapper = UIView()
        let platformView = UIView()
        wrapper.addSubview(platformView)
        owner.view.addSubview(wrapper)

        XCTAssertTrue(platformView.owningViewController === owner)
        XCTAssertNil(UIView().owningViewController)
    }
}
