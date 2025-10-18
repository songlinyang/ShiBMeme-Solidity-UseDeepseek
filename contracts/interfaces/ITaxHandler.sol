// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface ITaxHandler {
    struct TaxInfo {
        uint256 buyTax;
        uint256 sellTax;
        uint256 transferTax;
        address taxWallet;
        bool taxEnabled;
    }

    // 事件
    event TaxDistributed(uint256 amount, address indexed taxWallet);
    event TaxConfigUpdated(
        uint256 buyTax,
        uint256 sellTax,
        uint256 transferTax,
        address taxWallet,
        bool taxEnabled
    );

    // 获取当前税务配置
    function getTaxConfig() external view returns (TaxInfo memory);

    // 计算税费
    function calculateTax(
        address from,
        address to,
        uint256 amount,
        address uniswapPair
    ) external view returns (uint256);

    // 分配税费
    function distributeTax(uint256 taxAmount) external;

    // 更新税务配置
    function setTaxConfig(
        uint256 _buyTax,
        uint256 _sellTax,
        uint256 _transferTax,
        address _taxWallet,
        bool _taxEnabled
    ) external;

    // 设置费用排除地址
    function setExcludedFromFee(address account, bool excluded) external;

    // 检查地址是否被排除费用
    function isExcludedFromFee(address account) external view returns (bool);
        // 授权合约管理函数
    function authorizeContract(address _contract) external;
    // 撤销合约授权管理函数
    function revokeContract(address _contract) external;
}
